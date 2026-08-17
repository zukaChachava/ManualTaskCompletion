const std = @import("std");
const Io = std.Io;

const task_completion = @import("manual_task_completion");

pub fn main(init: std.process.Init) !void {
    const task = try task_completion.ManualTaskCompletion(i32).init(init.io, init.gpa);
    defer task.deinit();

    // Elsewhere in your program:
    try task.complete(42);

    // Wherever you need the result:
    const result = try task.awaitTaskCompletion();

    std.debug.print("Result: {}", .{result});
}

