#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <signal.h>
#include <sys/wait.h>
#include <wayland-client.h>
#include "ext-idle-notify-v1-client-protocol.h"

static struct ext_idle_notifier_v1 *idle_notifier = NULL;
static struct wl_seat *seat = NULL;

typedef struct {
    const char *on_idle;
    const char *on_resume;
    uint32_t timeout_ms;
    struct ext_idle_notification_v1 *notif;
} Rule;

static void run_bg(const char *cmd) {
    if (!cmd || !*cmd) return;
    pid_t pid = fork();
    if (pid == 0) {
        setsid();
        execl("/bin/sh", "sh", "-c", cmd, (char *)NULL);
        _exit(127);
    }
}

static void handle_idled(void *data, struct ext_idle_notification_v1 *n) {
    (void)n;
    Rule *r = (Rule *)data;
    run_bg(r->on_idle);
}

static void handle_resumed(void *data, struct ext_idle_notification_v1 *n) {
    (void)n;
    Rule *r = (Rule *)data;
    run_bg(r->on_resume);
}

static const struct ext_idle_notification_v1_listener notif_listener = {
    .idled = handle_idled,
    .resumed = handle_resumed,
};

static void registry_global(void *data, struct wl_registry *reg, uint32_t name,
                            const char *iface, uint32_t ver) {
    (void)data; (void)ver;
    if (strcmp(iface, ext_idle_notifier_v1_interface.name) == 0) {
        idle_notifier = wl_registry_bind(reg, name, &ext_idle_notifier_v1_interface, 1);
    } else if (strcmp(iface, wl_seat_interface.name) == 0 && !seat) {
        seat = wl_registry_bind(reg, name, &wl_seat_interface, 1);
    }
}

static void registry_remove(void *data, struct wl_registry *reg, uint32_t name) {
    (void)data; (void)reg; (void)name;
}

static const struct wl_registry_listener reg_listener = {
    .global = registry_global,
    .global_remove = registry_remove,
};

int main(void) {
    signal(SIGCHLD, SIG_IGN);
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) { fprintf(stderr, "Wayland connect failed\n"); return 1; }

    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);

    if (!idle_notifier || !seat) {
        fprintf(stderr, "Missing ext_idle_notifier_v1 or wl_seat\n");
        return 1;
    }

    Rule rules[] = {
        { "/home/furkan/.local/bin/ff-oled-dim dim", "/home/furkan/.local/bin/ff-oled-dim restore", 15000, NULL },
        { "/home/furkan/.local/bin/ff-arr-rate 60", "/home/furkan/.local/bin/ff-arr-rate 120", 30000, NULL },
        { "pidof swaylock || swaylock -f -c 000000", NULL, 240000, NULL },
        { "hyprctl dispatch dpms off", "hyprctl dispatch dpms on && /home/furkan/.local/bin/ff-oled-dim restore", 300000, NULL },
    };

    for (size_t i = 0; i < sizeof(rules) / sizeof(rules[0]); i++) {
        rules[i].notif = ext_idle_notifier_v1_get_idle_notification(idle_notifier, rules[i].timeout_ms, seat);
        ext_idle_notification_v1_add_listener(rules[i].notif, &notif_listener, &rules[i]);
    }
    wl_display_flush(dpy);

    while (wl_display_dispatch(dpy) != -1) {}
    return 0;
}
