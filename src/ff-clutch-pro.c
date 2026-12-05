#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static volatile sig_atomic_t running = 1;
static void on_sig(int s) { (void)s; running = 0; }

typedef struct {
    int min, max;
    int raw_val;
} AxisInfo;

static AxisInfo ax[ABS_CNT];
static double cfg_left_dz = 0.04, cfg_right_dz = 0.035;
static double cfg_left_gamma = 1.18, cfg_right_gamma = 1.35;
static double cfg_diag_boost = 0.12;

static void load_config(void) {
    FILE *f = fopen("/home/furkan/.config/ff-clutch-pro.conf", "r");
    if (!f) return;
    char line[128];
    while (fgets(line, sizeof(line), f)) {
        if (line[0] == '#' || line[0] == '\n') continue;
        double v;
        if (sscanf(line, "left_dz=%lf", &v) == 1 && v >= 0.0 && v <= 0.4) cfg_left_dz = v;
        else if (sscanf(line, "right_dz=%lf", &v) == 1 && v >= 0.0 && v <= 0.4) cfg_right_dz = v;
        else if (sscanf(line, "left_gamma=%lf", &v) == 1 && v >= 0.5 && v <= 3.0) cfg_left_gamma = v;
        else if (sscanf(line, "right_gamma=%lf", &v) == 1 && v >= 0.5 && v <= 3.0) cfg_right_gamma = v;
        else if (sscanf(line, "diag_boost=%lf", &v) == 1 && v >= 0.0 && v <= 0.4) cfg_diag_boost = v;
    }
    fclose(f);
}

static inline double clampd(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static void shape_stick(double rx, double ry, double dz, double gamma, int *out_x, int *out_y) {
    double r = hypot(rx, ry);
    if (r <= dz || r < 1e-6) {
        *out_x = 0;
        *out_y = 0;
        return;
    }
    double rn = clampd((r - dz) / (1.0 - dz), 0.0, 1.0);
    double rc = pow(rn, gamma);
    double ux = rx / r;
    double uy = ry / r;
    /* Gentle diagonal reach boost so square/under-reaching 3rd-party sticks hit full diagonals cleanly */
    double max_comp = fmax(fabs(ux), fabs(uy));
    double diag_boost = 1.0 + cfg_diag_boost * (1.0 - max_comp);
    double fx = clampd(ux * rc * diag_boost, -1.0, 1.0);
    double fy = clampd(uy * rc * diag_boost, -1.0, 1.0);
    *out_x = (int)lrint(fx * 32767.0);
    *out_y = (int)lrint(fy * 32767.0);
}

static int shape_trigger(int raw, int mn, int mx) {
    if (mx <= mn) return 0;
    double t = clampd((double)(raw - mn) / (double)(mx - mn), 0.0, 1.0);
    if (t <= 0.02) return 0;
    t = clampd((t - 0.02) / 0.93, 0.0, 1.0); /* 2% deadzone, 95% hair-trigger saturation */
    return (int)lrint(t * 255.0);
}

static double norm_axis(int code, int raw) {
    int mn = ax[code].min, mx = ax[code].max;
    if (mx <= mn) return 0.0;
    double mid = 0.5 * (mn + mx);
    double half = 0.5 * (mx - mn);
    return clampd((raw - mid) / half, -1.0, 1.0);
}

static void emit(int ufd, uint16_t type, uint16_t code, int32_t value) {
    struct input_event ev = {0};
    ev.type = type;
    ev.code = code;
    ev.value = value;
    (void)write(ufd, &ev, sizeof(ev));
}

static void setup_abs(int ufd, int code, int mn, int mx) {
    struct uinput_abs_setup abs = {0};
    abs.code = (uint16_t)code;
    abs.absinfo.minimum = mn;
    abs.absinfo.maximum = mx;
    abs.absinfo.fuzz = 0;
    abs.absinfo.flat = 0;
    ioctl(ufd, UI_ABS_SETUP, &abs);
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s /dev/input/eventX\n", argv[0]);
        return 1;
    }

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    load_config();

    int pfd = open(argv[1], O_RDWR | O_NONBLOCK);
    if (pfd < 0) {
        perror("open physical evdev");
        return 1;
    }

    char name[256] = "Controller";
    ioctl(pfd, EVIOCGNAME(sizeof(name)), name);
    if (strstr(name, "Pro Tuned") != NULL) {
        close(pfd);
        return 0; /* Never grab our own virtual device */
    }

    struct input_id phys_id = {0};
    ioctl(pfd, EVIOCGID, &phys_id);

    /* Maximize physical force-feedback gain */
    struct input_event gain_ev = {.type = EV_FF, .code = FF_GAIN, .value = 0xFFFF};
    (void)write(pfd, &gain_ev, sizeof(gain_ev));

    /* Read physical axis ranges */
    const int stick_axes[] = {ABS_X, ABS_Y, ABS_RX, ABS_RY, ABS_Z, ABS_RZ, ABS_HAT0X, ABS_HAT0Y};
    for (size_t i = 0; i < sizeof(stick_axes) / sizeof(stick_axes[0]); i++) {
        int c = stick_axes[i];
        struct input_absinfo info = {0};
        if (ioctl(pfd, EVIOCGABS(c), &info) == 0) {
            ax[c].min = info.minimum;
            ax[c].max = info.maximum;
            ax[c].raw_val = info.value;
        } else {
            ax[c].min = (c == ABS_Z || c == ABS_RZ) ? 0 : (c >= ABS_HAT0X ? -1 : -32768);
            ax[c].max = (c == ABS_Z || c == ABS_RZ) ? 255 : (c >= ABS_HAT0X ? 1 : 32767);
        }
    }

    if (ioctl(pfd, EVIOCGRAB, 1) < 0) {
        perror("EVIOCGRAB");
        close(pfd);
        return 1;
    }

    int ufd = open("/dev/uinput", O_RDWR | O_NONBLOCK);
    if (ufd < 0) {
        perror("open /dev/uinput");
        ioctl(pfd, EVIOCGRAB, 0);
        close(pfd);
        return 1;
    }

    ioctl(ufd, UI_SET_EVBIT, EV_KEY);
    ioctl(ufd, UI_SET_EVBIT, EV_ABS);
    ioctl(ufd, UI_SET_EVBIT, EV_SYN);
    ioctl(ufd, UI_SET_EVBIT, EV_FF);

    const int keys[] = {
        BTN_SOUTH, BTN_EAST, BTN_NORTH, BTN_WEST,
        BTN_TL, BTN_TR, BTN_SELECT, BTN_START, BTN_MODE,
        BTN_THUMBL, BTN_THUMBR,
        BTN_DPAD_UP, BTN_DPAD_DOWN, BTN_DPAD_LEFT, BTN_DPAD_RIGHT
    };
    for (size_t i = 0; i < sizeof(keys) / sizeof(keys[0]); i++) {
        ioctl(ufd, UI_SET_KEYBIT, keys[i]);
    }

    ioctl(ufd, UI_SET_ABSBIT, ABS_X);
    ioctl(ufd, UI_SET_ABSBIT, ABS_Y);
    ioctl(ufd, UI_SET_ABSBIT, ABS_RX);
    ioctl(ufd, UI_SET_ABSBIT, ABS_RY);
    ioctl(ufd, UI_SET_ABSBIT, ABS_Z);
    ioctl(ufd, UI_SET_ABSBIT, ABS_RZ);
    ioctl(ufd, UI_SET_ABSBIT, ABS_HAT0X);
    ioctl(ufd, UI_SET_ABSBIT, ABS_HAT0Y);

    setup_abs(ufd, ABS_X, -32767, 32767);
    setup_abs(ufd, ABS_Y, -32767, 32767);
    setup_abs(ufd, ABS_RX, -32767, 32767);
    setup_abs(ufd, ABS_RY, -32767, 32767);
    setup_abs(ufd, ABS_Z, 0, 255);
    setup_abs(ufd, ABS_RZ, 0, 255);
    setup_abs(ufd, ABS_HAT0X, -1, 1);
    setup_abs(ufd, ABS_HAT0Y, -1, 1);

    ioctl(ufd, UI_SET_FFBIT, FF_RUMBLE);
    ioctl(ufd, UI_SET_FFBIT, FF_PERIODIC);
    ioctl(ufd, UI_SET_FFBIT, FF_SQUARE);
    ioctl(ufd, UI_SET_FFBIT, FF_TRIANGLE);
    ioctl(ufd, UI_SET_FFBIT, FF_SINE);
    ioctl(ufd, UI_SET_FFBIT, FF_GAIN);

    struct uinput_setup usetup = {0};
    usetup.id.bustype = BUS_USB;
    usetup.id.vendor = 0x045e;
    usetup.id.product = 0x02ea; /* Xbox One S Controller (widely supported in SDL/Proton/games) */
    usetup.id.version = phys_id.version ? phys_id.version : 0x0408;
    snprintf(usetup.name, UINPUT_MAX_NAME_SIZE, "Xbox Wireless Controller (Pro Tuned)");
    usetup.ff_effects_max = 16;

    if (ioctl(ufd, UI_DEV_SETUP, &usetup) < 0 || ioctl(ufd, UI_DEV_CREATE) < 0) {
        perror("UI_DEV_CREATE");
        close(ufd);
        ioctl(pfd, EVIOCGRAB, 0);
        close(pfd);
        return 1;
    }

    int ff_map[64];
    for (int i = 0; i < 64; i++) ff_map[i] = -1;

    struct pollfd fds[2] = {
        {.fd = pfd, .events = POLLIN},
        {.fd = ufd, .events = POLLIN},
    };

    int dirty_l = 0, dirty_r = 0;
    int last_lx = 0, last_ly = 0, last_rx = 0, last_ry = 0;

    while (running) {
        int pr = poll(fds, 2, 250);
        if (pr < 0) {
            if (errno == EINTR) continue;
            break;
        }
        if (fds[0].revents & (POLLERR | POLLHUP | POLLNVAL)) break;

        if (fds[0].revents & POLLIN) {
            struct input_event ev;
            ssize_t n;
            while ((n = read(pfd, &ev, sizeof(ev))) == (ssize_t)sizeof(ev)) {
                if (ev.type == EV_KEY) {
                    emit(ufd, EV_KEY, ev.code, ev.value);
                } else if (ev.type == EV_ABS) {
                    if (ev.code == ABS_X || ev.code == ABS_Y) {
                        ax[ev.code].raw_val = ev.value;
                        dirty_l = 1;
                    } else if (ev.code == ABS_RX || ev.code == ABS_RY) {
                        ax[ev.code].raw_val = ev.value;
                        dirty_r = 1;
                    } else if (ev.code == ABS_Z || ev.code == ABS_RZ) {
                        emit(ufd, EV_ABS, ev.code, shape_trigger(ev.value, ax[ev.code].min, ax[ev.code].max));
                    } else if (ev.code == ABS_HAT0X || ev.code == ABS_HAT0Y) {
                        emit(ufd, EV_ABS, ev.code, ev.value);
                    }
                } else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
                    if (dirty_l) {
                        int sx, sy;
                        shape_stick(norm_axis(ABS_X, ax[ABS_X].raw_val), norm_axis(ABS_Y, ax[ABS_Y].raw_val), cfg_left_dz, cfg_left_gamma, &sx, &sy);
                        if (sx != last_lx) { emit(ufd, EV_ABS, ABS_X, sx); last_lx = sx; }
                        if (sy != last_ly) { emit(ufd, EV_ABS, ABS_Y, sy); last_ly = sy; }
                        dirty_l = 0;
                    }
                    if (dirty_r) {
                        int sx, sy;
                        shape_stick(norm_axis(ABS_RX, ax[ABS_RX].raw_val), norm_axis(ABS_RY, ax[ABS_RY].raw_val), cfg_right_dz, cfg_right_gamma, &sx, &sy);
                        if (sx != last_rx) { emit(ufd, EV_ABS, ABS_RX, sx); last_rx = sx; }
                        if (sy != last_ry) { emit(ufd, EV_ABS, ABS_RY, sy); last_ry = sy; }
                        dirty_r = 0;
                    }
                    emit(ufd, EV_SYN, SYN_REPORT, 0);
                }
            }
            if (n < 0 && errno != EAGAIN && errno != EWOULDBLOCK) break;
        }

        if (fds[1].revents & POLLIN) {
            struct input_event uev;
            ssize_t n;
            while ((n = read(ufd, &uev, sizeof(uev))) == (ssize_t)sizeof(uev)) {
                if (uev.type == EV_UINPUT) {
                    if (uev.code == UI_FF_UPLOAD) {
                        struct uinput_ff_upload up = {.request_id = (uint32_t)uev.value};
                        if (ioctl(ufd, UI_BEGIN_FF_UPLOAD, &up) == 0) {
                            int uid = up.effect.id;
                            struct ff_effect pe = up.effect;
                            pe.id = (uid >= 0 && uid < 64) ? ff_map[uid] : -1;
                            up.retval = ioctl(pfd, EVIOCSFF, &pe);
                            if (up.retval == 0 && uid >= 0 && uid < 64) {
                                ff_map[uid] = pe.id;
                            }
                            ioctl(ufd, UI_END_FF_UPLOAD, &up);
                        }
                    } else if (uev.code == UI_FF_ERASE) {
                        struct uinput_ff_erase er = {.request_id = (uint32_t)uev.value};
                        if (ioctl(ufd, UI_BEGIN_FF_ERASE, &er) == 0) {
                            int uid = (int)er.effect_id;
                            if (uid >= 0 && uid < 64 && ff_map[uid] >= 0) {
                                er.retval = ioctl(pfd, EVIOCRMFF, ff_map[uid]);
                                ff_map[uid] = -1;
                            } else {
                                er.retval = 0;
                            }
                            ioctl(ufd, UI_END_FF_ERASE, &er);
                        }
                    }
                } else if (uev.type == EV_FF) {
                    if (uev.code == FF_GAIN) {
                        struct input_event pe = {.type = EV_FF, .code = FF_GAIN, .value = 0xFFFF};
                        (void)write(pfd, &pe, sizeof(pe));
                    } else if (uev.code < 64 && ff_map[uev.code] >= 0) {
                        struct input_event pe = {.type = EV_FF, .code = (uint16_t)ff_map[uev.code], .value = uev.value};
                        (void)write(pfd, &pe, sizeof(pe));
                    }
                }
            }
        }
    }

    ioctl(ufd, UI_DEV_DESTROY);
    close(ufd);
    ioctl(pfd, EVIOCGRAB, 0);
    close(pfd);
    return 0;
}
