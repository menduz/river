// SPDX-FileCopyrightText: © 2026 menduz
// SPDX-License-Identifier: GPL-3.0-only

//! The global river_window_security_context_v1: it gives the window manager
//! the security context of the client of each window. Refer to
//! protocol/river-window-security-context-v1.xml.

const std = @import("std");
const wayland = @import("wayland");
const wl = wayland.server.wl;
const river = wayland.server.river;

const server = &@import("main.zig").server;

const Window = @import("Window.zig");

const log = std.log.scoped(.wm);

pub var global: *wl.Global = undefined;

/// The bound objects of all clients. Only the objects of the client of the
/// window manager get events.
var objects: wl.list.Head(river.WindowSecurityContextV1, null) = undefined;

var server_destroy: wl.Listener(*wl.Server) = .init(handleServerDestroy);

pub fn init() !void {
    global = try wl.Global.create(server.wl_server, river.WindowSecurityContextV1, 1, ?*anyopaque, null, bind);
    objects.init();
    server.wl_server.addDestroyListener(&server_destroy);
}

fn handleServerDestroy(_: *wl.Listener(*wl.Server), _: *wl.Server) void {
    global.destroy();
}

fn bind(client: *wl.Client, _: ?*anyopaque, version: u32, id: u32) void {
    const object = river.WindowSecurityContextV1.create(client, version, id) catch {
        client.postNoMemory();
        log.err("out of memory", .{});
        return;
    };
    object.setHandler(?*anyopaque, handleRequest, handleDestroy, null);
    objects.append(object);
}

fn handleDestroy(object: *river.WindowSecurityContextV1, _: ?*anyopaque) void {
    object.getLink().remove();
}

fn handleRequest(
    object: *river.WindowSecurityContextV1,
    request: river.WindowSecurityContextV1.Request,
    _: ?*anyopaque,
) void {
    switch (request) {
        .destroy => object.destroy(),
    }
}

/// Send the security context of the client of `window` to the objects of
/// the client of `window_v1`. Call it when river creates `window_v1`.
pub fn sendNew(window: *Window, window_v1: *river.WindowV1) void {
    const client = switch (window.impl) {
        .toplevel => |toplevel| toplevel.wlr_toplevel.base.surface.resource.getClient(),
        // The client is the Xwayland server of river: no security context.
        .xwayland => return,
        .destroying => unreachable,
    };
    const state = server.security_context_manager.lookupClient(client) orelse return;
    var it = objects.iterator(.forward);
    while (it.next()) |object| {
        if (object.getClient() != window_v1.getClient()) continue;
        object.sendSecurityContext(window_v1, state.sandbox_engine, state.app_id, state.instance_id);
    }
}
