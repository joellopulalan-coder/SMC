// Tests the parts of the daemon that decide how fast the fans run. Touches neither the SMC nor the
// fans and needs no root. Run through Scripts/test.sh.
#define main smcfan_main
#include "../Daemon/smcfan.c"
#undef main

static int failures;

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

int main(void) {
    const char *dir = getenv("TMPDIR");
    snprintf(path, sizeof path, "%s/smcfan-test-%d", dir ? dir : "/tmp", getpid());
    snprintf(temp_path, sizeof temp_path, "%s.new", path);
    test_curve();
    test_config();
    test_bad_config();
    test_change_detection();
    unlink(path);
    if (failures) printf("daemon: %d checks failed\n", failures);
    else printf("daemon: all checks passed\n");
    return failures != 0;
}
