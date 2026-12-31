// Tests the parts of the daemon that decide how fast the fans run. Touches neither the SMC nor the
// fans and needs no root. Run through Scripts/test.sh.
#define main smcfan_main
#include "../Daemon/smcfan.c"
#undef main

static int failures;

// Behave like an M3 or M4: macOS control reads as mode 3, and fan writes are refused until
// force test (Ftst) has been on for a few tries.
static bool needs_unlock;
static int unlock_tries, unlock_after = 6;

// A made-up SMC with two fans, instead of Core/smc.c. refuse_writes makes it reject every write.
static bool refuse_writes, refuse_targets;
static int refuse_next; // or only this many
static double fan_mode[2], fan_target[2], force_test;

kern_return_t smc_open(void) { return kIOReturnSuccess; }
void smc_close(void) {}
static const struct { const char *key; double value; } SENSORS[] = {{"Tp01", 45}, {"Tp02", 0}, {"Tg01", -3}, {"Tm01", 40}};
uint32_t smc_key_count(void) { return 4; }
bool smc_key_at(uint32_t index, char out[5]) { strcpy(out, SENSORS[index].key); return true; }
bool smc_read(const char *key, SMCValue *val) { (void)key; (void)val; return false; }
bool smc_to_double(const SMCValue *val, double *out) { (void)val; (void)out; return false; }

bool smc_read_double(const char *key, double *out) {
    for (int i = 0; i < 4; i++) {
        if (!strcmp(key, SENSORS[i].key)) { *out = SENSORS[i].value; return true; }
    }
    if (!strcmp(key + 2, "Mn")) *out = 2000;
    else if (!strcmp(key + 2, "Mx")) *out = 7000;
    else if (!strcmp(key + 2, "md")) *out = fan_mode[key[1] - '0'];
    else if (!strcmp(key, "Ftst")) *out = force_test;
    else return false;
    return true;
}

bool smc_write_u8(const char *key, uint8_t v) {
    if (refuse_next > 0) { refuse_next--; return false; }
    if (!refuse_writes && !strcmp(key, "Ftst")) {
        force_test = v;
        unlock_tries = 0;
        if (needs_unlock && v == 0) fan_mode[0] = fan_mode[1] = 3; // macOS takes over right away
        return true;
    }
    if (needs_unlock && (force_test == 0 || unlock_tries++ < unlock_after)) return false;
    if (refuse_writes || strcmp(key + 2, "md")) return false;
    fan_mode[key[1] - '0'] = v;
    return true;
}

bool smc_write_float(const char *key, float v) {
    if (refuse_writes || refuse_targets || strcmp(key + 2, "Tg")) return false;
    fan_target[key[1] - '0'] = v;
    return true;
}

#define CHECK(cond) do { if (!(cond)) { failures++; printf("%s:%d: failed: %s\n", __FILE__, __LINE__, #cond); } } while (0)
#define NEAR(a, b) CHECK(fabs((a) - (b)) < 0.0001)

static char path[1024], temp_path[1024];

/// Replaces the file the way the app does: write a new one, then rename it.
static void save(const char *text) {
    FILE *fp = fopen(temp_path, "w");
    fputs(text, fp);
    fclose(fp);
    rename(temp_path, path);
}

static void test_curve(void) {
    const Config *c = &DEFAULT_CONFIG; // 65:30 75:60 85:100, release 60
    NEAR(curve_pct(c, 65), 0.30);
    NEAR(curve_pct(c, 70), 0.45);
    NEAR(curve_pct(c, 75), 0.60);
    NEAR(curve_pct(c, 80), 0.80);
    NEAR(curve_pct(c, 85), 1.00);
    NEAR(curve_pct(c, 110), 1.00);
    // Cooling down: from the first point to minimum speed at the release threshold.
    NEAR(curve_pct(c, 62.5), 0.15);
    NEAR(curve_pct(c, 60), 0);
    NEAR(curve_pct(c, 40), 0);
    for (double t = 40; t < 110; t += 0.5) CHECK(curve_pct(c, t + 0.5) >= curve_pct(c, t));
}

static void test_config(void) {
    Config c = DEFAULT_CONFIG;
    save("profile=custom\nmode=curve\ntakeover=50\nrelease=45\npoint=50:5\npoint=80:50\npoint=100:100\n");
    CHECK(load_config(path, &c));
    CHECK(c.mode == MODE_CURVE && c.n == 3);
    NEAR(c.takeover, 50);
    NEAR(c.release, 45);
    NEAR(curve_pct(&c, 80), 0.5);

    save("mode=max\n"); // no points: keep the previous ones
    CHECK(load_config(path, &c) && c.mode == MODE_MAX && c.n == 3);
    save("mode=off\n");
    CHECK(load_config(path, &c) && c.mode == MODE_OFF);

    unlink(path);
    CHECK(!load_config(path, &c) && c.mode == MODE_OFF);
}

static void test_bad_config(void) {
    Config c = DEFAULT_CONFIG;
    save("takeover=60\nrelease=90\npoint=60:-20\npoint=70:400\n");
    load_config(path, &c);
    CHECK(c.release <= c.takeover);
    NEAR(c.pct[0], 0);
    NEAR(c.pct[1], 1);

    c = DEFAULT_CONFIG;
    save("point=10:1\npoint=20:2\npoint=30:3\npoint=40:4\npoint=50:5\npoint=60:6\npoint=70:7\npoint=80:8\npoint=90:9\n");
    load_config(path, &c);
    CHECK(c.n == MAX_POINTS);

    // The user can write this file and the daemon runs as root: never let a non-number reach the fans.
    c = DEFAULT_CONFIG;
    save("takeover=nan\nrelease=inf\npoint=nan:50\npoint=70:nan\npoint=inf:100\n");
    load_config(path, &c);
    NEAR(c.takeover, 65);
    NEAR(c.release, 60);
    CHECK(c.n == 3);
    for (double t = 0; t < 130; t += 1) {
        double pct = curve_pct(&c, t);
        CHECK(pct >= 0 && pct <= 1); // false for NaN
    }
}

/// Two saves within the same second must both be noticed.
static void test_change_detection(void) {
    save("mode=max\n");
    ConfigStamp first = config_stamp(path);
    CHECK(same_stamp(first, config_stamp(path)));
    save("mode=off\n"); // same length, right after it
    CHECK(!same_stamp(first, config_stamp(path)));
    unlink(path);
    CHECK(!same_stamp(first, config_stamp(path)));
}

/// Only a normal, small file is read: anything else could keep the daemon busy forever.
static void test_strange_files(void) {
    Config c = DEFAULT_CONFIG;
    unlink(path);
    symlink("/dev/zero", path);
    CHECK(!load_config(path, &c));
    unlink(path);
    mkfifo(path, 0600);
    CHECK(!load_config(path, &c));
    unlink(path);
    save("mode=off\n");
    truncate(path, 1 << 20);
    CHECK(!load_config(path, &c));
    CHECK(c.mode == MODE_CURVE);
    save("");
    load_config(path, &c);
    CHECK(c.mode == MODE_CURVE && c.n == 3);
}

static void test_control(void) {
    Config c = DEFAULT_CONFIG;
    Control s = {0};
    n_fans = 2;
    control_step(&c, &s, 50, false);
    CHECK(!s.manual && fan_mode[0] == 0);

    for (int i = 0; i < 30; i++) control_step(&c, &s, 90, false);
    CHECK(s.manual && fan_mode[0] == 1 && fan_mode[1] == 1);
    NEAR(fan_target[0], 7000);

    // Between release and takeover it keeps control, below release it lets go.
    for (int i = 0; i < 30; i++) control_step(&c, &s, 62, false);
    CHECK(s.manual && fan_mode[0] == 1);
    for (int i = 0; i < 30; i++) control_step(&c, &s, 50, false);
    CHECK(!s.manual && fan_mode[0] == 0 && fan_mode[1] == 0);

    // The SMC refuses at the moment of handing back: keep trying until it works.
    c.mode = MODE_MAX;
    control_step(&c, &s, 50, false);
    CHECK(fan_mode[0] == 1);
    c.mode = MODE_OFF;
    refuse_writes = true;
    control_step(&c, &s, 50, false);
    CHECK(fan_mode[0] == 1);
    refuse_writes = false;
    control_step(&c, &s, 50, false);
    CHECK(fan_mode[0] == 0 && fan_mode[1] == 0 && !s.held && s.refused == 0);

    // Refused, but macOS already controls the fans: nothing to hand back, so no error either.
    refuse_writes = true;
    CHECK(release_all());
    fan_mode[1] = 1;
    CHECK(!release_all());
    fan_mode[1] = 0;
    refuse_writes = false;

    // Stopping: no next round, so it tries again by itself.
    fan_mode[0] = fan_mode[1] = 1;
    refuse_next = 3;
    CHECK(release_for_good() && fan_mode[0] == 0 && fan_mode[1] == 0);

    // Older Macs: also undo the force test left on by an instance that crashed.
    has_ftst = true;
    force_test = 1;
    CHECK(release_all() && force_test == 0);
    has_ftst = false;
}

static void test_older_macs(void) {
    Config c = DEFAULT_CONFIG;
    Control s = {0};
    n_fans = 2;
    has_ftst = needs_unlock = true;
    ftst_set = false;
    fan_mode[0] = fan_mode[1] = 3;
    force_test = 0;
    CHECK(release_all()); // mode 3 is macOS too: nothing to hand back

    c.mode = MODE_MAX;
    for (int i = 0; i < 6; i++) control_step(&c, &s, 50, false);
    CHECK(force_test == 1 && fan_mode[0] == 1 && fan_mode[1] == 1);
    CHECK(s.refused == 0); // refusals while unlocking are normal

    // Sleep: the SMC forgets the unlock and macOS has the fans again.
    force_test = 0;
    fan_mode[0] = fan_mode[1] = 3;
    for (int i = 0; i < 6; i++) control_step(&c, &s, 50, false);
    CHECK(fan_mode[0] == 1 && fan_mode[1] == 1);

    c.mode = MODE_OFF;
    for (int i = 0; i < 3; i++) control_step(&c, &s, 50, false);
    CHECK(force_test == 0 && fan_mode[0] == 3 && !s.held);

    // A Mac that never unlocks: don't leave Ftst on, because then nobody may be cooling. Try again later.
    unlock_after = 1000;
    c.mode = MODE_MAX;
    for (int i = 0; i < REFUSALS_BEFORE_REPORT; i++) control_step(&c, &s, 50, false);
    CHECK(force_test == 0 && s.pause > 0);
    control_step(&c, &s, 50, false);
    CHECK(force_test == 0);
    unlock_after = 6;
    for (int i = 0; i < PAUSE_ROUNDS + 6; i++) control_step(&c, &s, 50, false);
    CHECK(fan_mode[0] == 1 && fan_mode[1] == 1);
    CHECK(release_all());
    has_ftst = needs_unlock = false;
    fan_mode[0] = fan_mode[1] = 0;
}

static void rounds(const Config *c, Control *s, int n, double hot) {
    for (int i = 0; i < n; i++) control_step(c, s, hot, false);
}

/// The unlock gives up for a minute when a Mac keeps refusing. That may never keep the fans or Ftst stuck.
static void test_pause(void) {
    Config c = DEFAULT_CONFIG;
    n_fans = 2;
    has_ftst = needs_unlock = true;
    c.mode = MODE_MAX;

    // Refused while in manual mode, hand-back included: keep handing back during the pause.
    Control s = {0};
    unlock_after = 0;
    rounds(&c, &s, 3, 90);
    CHECK(fan_mode[0] == 1);
    refuse_writes = true;
    rounds(&c, &s, REFUSALS_BEFORE_REPORT, 90);
    CHECK(s.pause > 0 && fan_mode[0] == 1);
    refuse_writes = false;
    rounds(&c, &s, 1, 90);
    CHECK(fan_mode[0] != 1 && fan_mode[1] != 1 && force_test == 0);

    // Refusals while handing back don't count for the next unlock.
    s = (Control){0};
    unlock_after = 0;
    rounds(&c, &s, 3, 90);
    c.mode = MODE_OFF;
    refuse_writes = true;
    rounds(&c, &s, REFUSALS_BEFORE_REPORT + 5, 90);
    refuse_writes = false;
    unlock_after = 1000000;
    fan_mode[0] = fan_mode[1] = 3;
    force_test = 0;
    c.mode = MODE_MAX;
    rounds(&c, &s, REFUSALS_BEFORE_REPORT, 90);
    CHECK(s.pause > 0 && force_test == 0);

    // Switching off and on again doesn't cut the pause short.
    c.mode = MODE_OFF;
    rounds(&c, &s, 2, 90);
    c.mode = MODE_MAX;
    rounds(&c, &s, 2, 90);
    CHECK(s.pause > 0 && force_test == 0);

    unlock_after = 6;
    CHECK(release_all());
    has_ftst = needs_unlock = false;
    fan_mode[0] = fan_mode[1] = 0;
}

/// Manual mode without a speed would leave the fan at its old target, however hot it gets.
static void test_refused_target(void) {
    Config c = DEFAULT_CONFIG;
    c.mode = MODE_MAX;
    Control s = {0};
    n_fans = 2;
    refuse_targets = true;
    rounds(&c, &s, 3, 100);
    CHECK(fan_mode[0] == 0 && fan_mode[1] == 0);
    refuse_targets = false;
    rounds(&c, &s, 1, 100);
    CHECK(fan_mode[0] == 1 && fan_mode[1] == 1);

    // One refusal is no reason to let go of a fan that runs at a good speed.
    refuse_targets = true;
    rounds(&c, &s, 1, 100);
    CHECK(fan_mode[0] == 1 && fan_target[0] == 7000);
    refuse_targets = false;
    rounds(&c, &s, 1, 100);
    CHECK(release_all());
}

/// Sensors of cores that are asleep read 0 or less; they must count once the core wakes up.
static void test_sleeping_sensors(void) {
    n_cpu = n_gpu = 0;
    find_sensors();
    CHECK(n_cpu == 2 && n_gpu == 1);
    double avg, max;
    read_group(cpu_keys, n_cpu, &avg, &max);
    NEAR(avg, 45);
    NEAR(max, 45);
}

int main(void) {
    alarm(20); // a daemon that hangs is a failure too
    const char *dir = getenv("TMPDIR");
    snprintf(path, sizeof path, "%s/smcfan-test-%d", dir ? dir : "/tmp", getpid());
    snprintf(temp_path, sizeof temp_path, "%s.new", path);
    test_curve();
    test_config();
    test_bad_config();
    test_change_detection();
    test_strange_files();
    test_control();
    test_older_macs();
    test_pause();
    test_refused_target();
    test_sleeping_sensors();
    unlink(path);
    if (failures) printf("daemon: %d checks failed\n", failures);
    else printf("daemon: all checks passed\n");
    return failures != 0;
}
