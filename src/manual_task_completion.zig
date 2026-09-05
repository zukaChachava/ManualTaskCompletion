const std = @import("std");
const Allocator = std.mem.Allocator;
const Io = std.Io;
const Mutex = Io.Mutex;
const Condition = Io.Condition;

pub fn ManualTaskCompletion(comptime T: type) type {
    return struct {
        const Self = @This();
        const TaskResult = Result(T);

        io: Io,
        mutex: Mutex,
        condition: Condition,
        taskResult: TaskResult,
        allocator: Allocator,
        completed: bool,

        pub fn init(io: Io, allocator: Allocator) Allocator.Error!*Self {
            const item = try allocator.create(Self);

            item.* = .{
                .allocator = allocator,
                .io = io,
                .condition = Condition.init,
                .mutex = Mutex.init,
                .taskResult = .None,
                .completed = false,
            };

            return item;
        }

        pub fn isCompleted(self: *Self) bool {
            return self.completed;
        }

        pub fn awaitTaskCompletion(self: *Self) Io.Cancelable!T {
            try self.mutex.lock(self.io);
            defer self.mutex.unlock(self.io);

            while(!self.completed){
                try self.condition.wait(self.io, &self.mutex);
            }
 
            return self.taskResult.Value;
        }

        pub fn complete(self: *Self, value: T) Io.Cancelable!void {
            try self.mutex.lock(self.io);
            defer self.mutex.unlock(self.io);

            if(self.completed)
                return;

            self.completed = true;
            self.taskResult = .{.Value = value};
            self.condition.broadcast(self.io);
        }

        pub fn deinit(self: *Self) void {
            self.allocator.destroy(self);
        }
    };
}

fn Result(comptime T: type) type {
    return union(enum){
        None,
        Value: T
    };
}

test "ManualTaskCompletion: immediate completion and await" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;

    const Task = ManualTaskCompletion(i32);
    const task = try Task.init(io, allocator);
    defer task.deinit();

    try task.complete(42);

    const result = try task.awaitTaskCompletion();
    try std.testing.expectEqual(@as(i32, 42), result);
}

test "ManualTaskCompletion: evented / asynchronous concurrent wait and complete" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;

    const Task = ManualTaskCompletion([]const u8);
    const task = try Task.init(io, allocator);
    defer task.deinit();

    const workerFn = struct {
        fn run(t: *Task, target_io: Io) void {
            target_io.sleep(.fromMilliseconds(20), .awake) catch {};
            t.complete("success") catch |err| {
                std.debug.print("Failed to complete task: {}\n", .{err});
            };
        }
    }.run;

    var background_task = io.async(workerFn, .{ task, io });
    defer _ = background_task.cancel(io);

    const result = try task.awaitTaskCompletion();
    try std.testing.expectEqualStrings("success", result);

    _ = background_task.await(io);
}

test "ManualTaskCompletion: multiple completions are idempotent" {
    const allocator = std.testing.allocator;
    const io = std.testing.io;

    const Task = ManualTaskCompletion(usize);
    const task = try Task.init(io, allocator);
    defer task.deinit();

    try task.complete(100);
    try task.complete(200);

    const result = try task.awaitTaskCompletion();
    try std.testing.expectEqual(@as(usize, 100), result);
}