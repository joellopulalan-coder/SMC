// smcfan: fan curve control for Apple Silicon MacBooks (developed on an M5 Max, Mac17,7).
//
//   smcfan status               show temperatures and fans (no root needed)
//   smcfan keys [prefix]        list readable SMC keys, e.g. "smcfan keys F" (for hardware reports)
//   sudo smcfan run             keep the default curve active; Ctrl-C hands the fans back to macOS
//   sudo smcfan daemon <config> like run, but reads profile and curve from <config> (used by launchd)
//   sudo smcfan auto            hand the fans back to macOS right away
//
// Below the takeover threshold smcfan lets macOS control the fans. Above it, smcfan takes over
// and interpolates linearly between the curve points.
//
// Config file, one setting per line (unknown lines are ignored):
//   mode=curve        off | curve | max
//   takeover=65       take over the fans at or above this temperature (°C)
//   release=60        hand them back to macOS below this temperature (°C)
//   point=65:30       temperature (°C) : fan percentage between F*Mn and F*Mx
//   point=75:60
//   point=85:100

#include "smc.h"
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef SMCFAN_VERSION
#define SMCFAN_VERSION "dev"
#endif

#define MAX_POINTS 8

typedef enum { MODE_OFF, MODE_CURVE, MODE_MAX } Mode;

typedef struct {
    Mode mode;
    double takeover, release; // take over at or above takeover, back to macOS below release
    int n;
    double temp[MAX_POINTS], pct[MAX_POINTS]; // pct: 0..1 between F*Mn and F*Mx
} Config;

static const Config DEFAULT_CONFIG = {
    .mode = MODE_CURVE,
    .takeover = 65,
    .release = 60,
    .n = 3,
    .temp = {65, 75, 85},
    .pct = {0.30, 0.60, 1.00},
};

static const double SMOOTHING = 0.3; // EMA factor; higher = reacts faster
static const unsigned INTERVAL_S = 2;
static const char *LOCK_PATH = "/var/run/smcfan.lock";

#define MAX_SENSORS 256
#define MAX_FANS 10 // one digit in the key names
static char cpu_keys[MAX_SENSORS][5], gpu_keys[MAX_SENSORS][5];
static int n_cpu, n_gpu, n_fans;
static volatile sig_atomic_t stop;

// Manual-mode key suffix: "md" on M5-generation Macs, "Md" on earlier Apple Silicon.
static const char *mode_suffix = "md";
// Earlier Apple Silicon may only accept manual mode after "Ftst" (force test) is set to 1.
static bool has_ftst, ftst_set;
// How many rounds in a row writes may fail before that is worth reporting. The unlock through Ftst
// reportedly takes up to 15 seconds, so there the first refusals are normal.
static const int REFUSALS_BEFORE_REPORT = 10;
static const int PAUSE_ROUNDS = 30; // after a failed unlock

static void find_sensors(void) {
    uint32_t n = smc_key_count();
    for (uint32_t i = 0; i < n; i++) {
        char k[5];
        double t;
        if (!smc_key_at(i, k) || k[0] != 'T') continue;
        // Any value will do: sensors of sleeping cores read 0 or less. read_group skips those.
        if (!smc_read_double(k, &t)) continue;
        if (k[1] == 'p' && n_cpu < MAX_SENSORS) strcpy(cpu_keys[n_cpu++], k);
        if (k[1] == 'g' && n_gpu < MAX_SENSORS) strcpy(gpu_keys[n_gpu++], k);
    }
    double f;
    n_fans = smc_read_double("FNum", &f) ? (int)fmin(fmax(f, 0), MAX_FANS) : 0;
    if (!smc_read_double("F0md", &f) && smc_read_double("F0Md", &f)) mode_suffix = "Md";
    has_ftst = smc_read_double("Ftst", &f);
}

static void read_group(char keys[][5], int n, double *avg, double *max) {
    double sum = 0, hi = 0, t;
    int ok = 0;
    for (int i = 0; i < n; i++) {
        if (!smc_read_double(keys[i], &t) || t < 10 || t > 130) continue;
        sum += t;
        ok++;
        if (t > hi) hi = t;
    }
    *avg = ok ? sum / ok : 0;
    *max = hi;
}

// Reads path into c; a missing or invalid file leaves c unchanged.
static bool load_config(const char *path, Config *c) {
    // The user owns this file and could put anything there: only read a normal file of a sane size,
    // so a device or a pipe can't keep the daemon from handing back the fans.
    char text[4096];
    struct stat st;
    int fd = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return false;
    ssize_t len = fstat(fd, &st) == 0 && S_ISREG(st.st_mode) && st.st_size <= (off_t)sizeof text
                      ? read(fd, text, sizeof text) : -1;
    close(fd);
    FILE *fp = len > 0 ? fmemopen(text, (size_t)len, "r") : NULL;
    if (!fp) return false;
    Config next = *c;
    next.n = 0;
    char line[128];
    while (fgets(line, sizeof line, fp)) {
        double a, b;
        char mode[16];
        if (sscanf(line, "mode=%15s", mode) == 1) {
            next.mode = !strcmp(mode, "off") ? MODE_OFF : !strcmp(mode, "max") ? MODE_MAX : MODE_CURVE;
        } else if (sscanf(line, "takeover=%lf", &a) == 1) {
            if (isfinite(a)) next.takeover = a; // %lf also accepts "nan" and "inf"
        } else if (sscanf(line, "release=%lf", &a) == 1) {
            if (isfinite(a)) next.release = a;
        } else if (sscanf(line, "point=%lf:%lf", &a, &b) == 2 && next.n < MAX_POINTS) {
            if (!isfinite(a) || !isfinite(b)) continue;
            next.temp[next.n] = a;
            next.pct[next.n] = fmin(fmax(b / 100.0, 0), 1);
            next.n++;
        }
    }
    fclose(fp);
    if (next.n == 0) {
        memcpy(next.temp, c->temp, sizeof next.temp);
        memcpy(next.pct, c->pct, sizeof next.pct);
        next.n = c->n;
    }
    if (next.release > next.takeover) next.release = next.takeover;
    *c = next;
    return true;
}

static double curve_pct(const Config *c, double t) {
    if (t <= c->temp[0]) {
        // Between the release threshold and the first point, ramp down to 0% (= minimum speed),
        // so the fans settle gradually after a spike instead of staying at the first point.
        if (c->temp[0] <= c->release) return c->pct[0];
        double f = (t - c->release) / (c->temp[0] - c->release);
        return c->pct[0] * fmin(fmax(f, 0), 1);
    }
    for (int i = 1; i < c->n; i++) {
        if (t <= c->temp[i]) {
            double f = (t - c->temp[i - 1]) / (c->temp[i] - c->temp[i - 1]);
            return c->pct[i - 1] + f * (c->pct[i] - c->pct[i - 1]);
        }
    }
    return c->pct[c->n - 1];
}

static void fan_key(char out[5], int fan, const char *suffix) {
    snprintf(out, 5, "F%d%s", fan, suffix);
}

static bool set_manual(int fan, bool manual) {
    char k[5];
    double ftst;
    fan_key(k, fan, mode_suffix);
    if (smc_write_u8(k, manual ? 1 : 0)) return true;
    // Read Ftst instead of remembering it: sleep reportedly resets it. The SMC may need several
    // seconds to accept manual mode after this; the next rounds try again.
    if (manual && has_ftst && smc_read_double("Ftst", &ftst) && ftst == 0 && smc_write_u8("Ftst", 1)) {
        ftst_set = true;
        return smc_write_u8(k, 1);
    }
    return false;
}

static bool set_target(int fan, double pct) {
    char kmn[5], kmx[5], ktg[5];
    double mn, mx;
    fan_key(kmn, fan, "Mn");
    fan_key(kmx, fan, "Mx");
    fan_key(ktg, fan, "Tg");
    if (!smc_read_double(kmn, &mn) || !smc_read_double(kmx, &mx)) return false;
    return smc_write_float(ktg, (float)(mn + pct * (mx - mn)));
}

// Only mode 1 is manual. macOS control reads as 0, and on some M3 and M4 Macs also as 3.
static bool is_automatic(int fan) {
    char k[5];
    double mode;
    fan_key(k, fan, mode_suffix);
    return smc_read_double(k, &mode) && mode != 1;
}

// Hands all fans back to macOS. False if one is still in manual mode because the SMC refused.
static bool release_all(void) {
    bool ok = true;
    for (int f = 0; f < n_fans; f++) ok &= set_manual(f, false) || is_automatic(f);
    // Read it back: a previous instance that crashed may have left it on.
    double ftst = 0;
    if (has_ftst && (ftst_set || (smc_read_double("Ftst", &ftst) && ftst != 0))) {
        if (smc_write_u8("Ftst", 0)) ftst_set = false;
        else ok = false;
    }
    return ok;
}

// For when no next round follows: keeps trying for about 3 seconds.
static bool release_for_good(void) {
    for (int i = 0; i < 15; i++) {
        if (release_all()) return true;
        usleep(200000);
    }
    return false;
}

typedef struct {
    double smooth;
    bool manual;       // smcfan wants control
    bool held;         // the fans may still be in manual mode
    int refused;       // rounds in a row in which the SMC refused writes
    int no_speed;      // rounds in a row in which a fan was in manual mode but refused its speed
    int pause;         // rounds left before trying to unlock again
} Control;

// One round of the control loop: hot is the hottest sensor. Returns the fan percentage (0..1).
static double control_step(const Config *c, Control *s, double hot, bool log) {
    s->smooth = s->smooth == 0 ? hot : s->smooth + SMOOTHING * (hot - s->smooth);
    bool want = c->mode == MODE_MAX ||
                (c->mode == MODE_CURVE && s->smooth >= (s->manual ? c->release : c->takeover));
    double pct = c->mode == MODE_MAX ? 1.0 : curve_pct(c, s->smooth);
    if (want && !s->manual && log) fprintf(stderr, "%.1f °C: taken over\n", s->smooth);
    if (want != s->manual) s->refused = 0; // refusals while handing back say nothing about taking over
    s->manual = want;
    if (s->pause > 0) {
        s->pause--;
        if (s->held) s->held = !release_all(); // macOS should have the fans during the pause
        return pct;
    }

    bool ok = true;
    if (want) {
        // Set again every round: after sleep/wake the SMC may fall back to automatic.
        s->held = true;
        bool refused[MAX_FANS] = {false}, any = false;
        for (int f = 0; f < n_fans; f++) {
            if (!set_manual(f, true)) ok = false;
            else if (!set_target(f, pct)) ok = false, refused[f] = any = true;
        }
        s->no_speed = any ? s->no_speed + 1 : 0;
        // Such a fan stays at its old target, however hot it gets. After a second refusal macOS
        // gets it back until the next round.
        for (int f = 0; s->no_speed > 1 && f < n_fans; f++) {
            if (refused[f]) set_manual(f, false);
        }
    } else if (s->held) {
        ok = release_all(); // when refused, tried again next round
        s->held = !ok;
        if (ok && log) fprintf(stderr, "%.1f °C: back to macOS\n", s->smooth);
    }
    int limit = has_ftst ? REFUSALS_BEFORE_REPORT : 1;
    s->refused = ok ? 0 : s->refused < limit ? s->refused + 1 : limit + 1;
    if (s->refused == limit) {
        fprintf(stderr, "The SMC refuses writes to the fans.\n");
        if (want && has_ftst) {
            // Ftst makes macOS keep off the fans. Don't leave it on while we can't control them either.
            release_all();
            s->pause = PAUSE_ROUNDS;
            s->refused = 0;
        }
    }
    return pct;
}

static void print_status(void) {
    double cavg, cmax, gavg, gmax;
    read_group(cpu_keys, n_cpu, &cavg, &cmax);
    read_group(gpu_keys, n_gpu, &gavg, &gmax);
    printf("CPU  avg %5.1f °C  max %5.1f °C  (%d sensors)\n", cavg, cmax, n_cpu);
    printf("GPU  avg %5.1f °C  max %5.1f °C  (%d sensors)\n", gavg, gmax, n_gpu);
    for (int f = 0; f < n_fans; f++) {
        char k[5];
        double ac = 0, tg = 0, mn = 0, mx = 0, md = 0;
        fan_key(k, f, "Ac"); smc_read_double(k, &ac);
        fan_key(k, f, "Tg"); smc_read_double(k, &tg);
        fan_key(k, f, "Mn"); smc_read_double(k, &mn);
        fan_key(k, f, "Mx"); smc_read_double(k, &mx);
        fan_key(k, f, mode_suffix); smc_read_double(k, &md);
        printf("Fan %d  %4.0f rpm  (target %4.0f, range %4.0f-%4.0f)  %s\n",
               f, ac, tg, mn, mx, md == 1 ? "manual" : "macOS");
    }
}

static void print_keys(const char *prefix) {
    size_t plen = prefix ? strlen(prefix) : 0;
    uint32_t n = smc_key_count();
    for (uint32_t i = 0; i < n; i++) {
        char k[5];
        SMCValue v;
        double d;
        if (!smc_key_at(i, k) || (plen && strncmp(k, prefix, plen) != 0) || !smc_read(k, &v)) continue;
        if (smc_to_double(&v, &d)) printf("%s  [%s]  %.3f\n", k, v.type, d);
        else printf("%s  [%s]  (%u bytes)\n", k, v.type, v.size);
    }
}

static void on_signal(int sig) {
    (void)sig;
    stop = 1;
}

// Tells whether the config file was replaced or changed since the last look. The app writes a new
// file on every save, several times a second while a curve slider moves, so whole seconds won't do.
typedef struct {
    ino_t inode;
    off_t size;
    struct timespec modified;
} ConfigStamp;

static ConfigStamp config_stamp(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return (ConfigStamp){0};
    return (ConfigStamp){st.st_ino, st.st_size, st.st_mtimespec};
}

static bool same_stamp(ConfigStamp a, ConfigStamp b) {
    return a.inode == b.inode && a.size == b.size &&
           a.modified.tv_sec == b.modified.tv_sec && a.modified.tv_nsec == b.modified.tv_nsec;
}

// config_path NULL: default curve with live output (run). Otherwise daemon mode with log lines.
static int control_loop(const char *config_path) {
    if (geteuid() != 0) {
        fprintf(stderr, "Writing to the SMC requires root: sudo %s run\n", getprogname());
        return 1;
    }
    // One instance at a time; the lock is released automatically when the process exits.
    // A refused second instance never touches the fans.
    int lock = open(LOCK_PATH, O_RDWR | O_CREAT, 0644);
    if (lock < 0 || flock(lock, LOCK_EX | LOCK_NB) != 0) {
        fprintf(stderr, "smcfan is already running (lock: %s). Stop that one first.\n", LOCK_PATH);
        return 1;
    }
    fchmod(lock, 0644); // so the app can see whether the daemon runs
    signal(SIGINT, on_signal);
    signal(SIGTERM, on_signal);
    signal(SIGHUP, on_signal); // terminal tab closed
    // Start from a known state: a previous instance may have left the fans in manual mode.
    Control control = {.held = !release_all()};

    Config cfg = DEFAULT_CONFIG;
    ConfigStamp loaded = {0};
    bool live = config_path == NULL;

    if (live)
        printf("Curve active: takeover at %.0f °C, back to macOS below %.0f °C. Ctrl-C to stop.\n",
               cfg.takeover, cfg.release);
    else
        fprintf(stderr, "smcfan %s daemon started, config: %s\n", SMCFAN_VERSION, config_path);

    while (!stop) {
        if (config_path) {
            ConfigStamp now = config_stamp(config_path);
            if (!same_stamp(now, loaded)) {
                loaded = now; // taken before reading, so a save in between is picked up next round
                if (load_config(config_path, &cfg))
                    fprintf(stderr, "Config loaded: mode=%d, takeover %.0f °C, %d points\n",
                            cfg.mode, cfg.takeover, cfg.n);
            }
        }

        double cavg, cmax, gavg, gmax;
        read_group(cpu_keys, n_cpu, &cavg, &cmax);
        read_group(gpu_keys, n_gpu, &gavg, &gmax);
        double pct = control_step(&cfg, &control, fmax(cmax, gmax), !live);

        if (live) {
            printf("\r%5.1f °C (CPU %5.1f, GPU %5.1f)  ->  ", control.smooth, cmax, gmax);
            if (control.manual) printf("%3.0f%%   ", pct * 100);
            else printf("macOS  ");
            fflush(stdout);
        }
        sleep(INTERVAL_S);
    }
    // Explicitly here, while the SMC connection is still open (main closes it afterwards).
    const char *result = release_for_good() ? "fans handed back to macOS" : "but the SMC refuses to hand back the fans";
    if (live) printf("\nStopped, %s.\n", result);
    else fprintf(stderr, "smcfan daemon stopped, %s.\n", result);
    return 0;
}

int main(int argc, char **argv) {
    const char *cmd = argc > 1 ? argv[1] : "status";
    if (!strcmp(cmd, "version") || !strcmp(cmd, "--version")) {
        printf("smcfan %s\n", SMCFAN_VERSION);
        return 0;
    }
    if (smc_open() != kIOReturnSuccess) {
        fprintf(stderr, "Can't open AppleSMC.\n");
        return 1;
    }
    find_sensors();

    int rc = 0;
    if (!strcmp(cmd, "status")) {
        print_status();
    } else if (!strcmp(cmd, "keys")) {
        print_keys(argc > 2 ? argv[2] : NULL);
    } else if (!strcmp(cmd, "run")) {
        rc = control_loop(NULL);
    } else if (!strcmp(cmd, "daemon") && argc > 2) {
        rc = control_loop(argv[2]);
    } else if (!strcmp(cmd, "auto")) {
        if (!release_for_good()) {
            fprintf(stderr, "The SMC refuses to hand back the fans (this needs sudo).\n");
            rc = 1;
        }
        print_status();
    } else {
        fprintf(stderr, "Usage: %s [status | keys [prefix] | run | daemon <config> | auto | version]\n", argv[0]);
        rc = 2;
    }
    smc_close();
    return rc;
}
