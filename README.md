# ManualTaskCompletion

A thread-safe, I/O-aware primitive for Zig that lets one part of your program asynchronously wait for a value produced by another part of the program.

`ManualTaskCompletion` is built for cases where a task's completion isn't triggered by a native system event (like a socket read or timer), but by manual intervention or custom business logic — for example, a background worker finishing a computation, an external callback firing, or a multi-step workflow reaching its final state.

## Features

- **Synchronization** — Uses a `Mutex` and `Condition` variable internally to handle blocking waits efficiently, without busy-polling.
- **Idempotency** — Once a task is completed, subsequent completion attempts are safely ignored.
- **Async / Evented I/O** — Fully compatible with Zig's `std.Io` interface.
- **Memory managed** — Lifecycle is managed through a caller-provided allocator.

## Table of Contents

- [Installation](#installation)
- [Quick Start](#quick-start)
- [Usage Example: Multi-threaded](#usage-example-multi-threaded)
- [API Reference](#api-reference)
- [Thread Safety](#thread-safety)
- [Contributing](#contributing)
- [License](#license)

## Installation

Add `ManualTaskCompletion` to your Zig project using the native Zig package manager. Replace `<commit_hash_or_tag>` with a valid git tag or commit hash:

```bash
zig fetch --save https://github.com/zukaChachava/ManualTaskCompletion/archive/<commit_hash_or_tag>.tar.gz
```

Then add it to your `build.zig`:

```zig
const manual_task_completion_dep = b.dependency("manual_task_completion", .{
    .target = target,
    .optimize = optimize,
});
exe.root_module.addImport(
    "manual_task_completion",
    manual_task_completion_dep.module("manual_task_completion"),
);
```

## Quick Start

```zig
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
```

## Usage Example: Multi-threaded

A background worker thread performs a task and fulfills the completion primitive, while the main thread safely waits for the result:

```zig
const std = @import("std");
const Io = std.Io;
const ManualTaskCompletion = @import("manual_task_completion").ManualTaskCompletion;

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;
    const io: Io = init.io;

    // Create a ManualTaskCompletion instance that resolves to an i32 value
    const Task = ManualTaskCompletion(i32);
    const task = try Task.init(io, allocator);
    defer task.deinit();

    const WorkerContext = struct {
        task: *Task,
        io: Io,

        fn run(ctx: @This()) !void {
            std.debug.print("Background worker starting work...\n", .{});

            // Simulate some intensive background work
            try ctx.io.sleep(.fromMilliseconds(20), .awake);

            // Complete the task with a final result
            ctx.task.complete(999) catch |err| {
                std.debug.print("Failed to complete task: {}\n", .{err});
            };

            std.debug.print("Background worker completed the task.\n", .{});
        }
    };

    const thread = try std.Thread.spawn(.{}, WorkerContext.run, .{
        WorkerContext{ .task = task, .io = io },
    });

    std.debug.print("Main thread waiting for task completion...\n", .{});

    // Blocks efficiently using the condition variable until complete() is called
    const result = try task.awaitTaskCompletion();

    std.debug.print("Task finished successfully with result: {}\n", .{result});

    thread.join();
}
```

## API Reference

### `ManualTaskCompletion(comptime T: type)`

Generic type constructor. Returns a completion primitive that resolves to a value of type `T`.

| Method | Description |
|---|---|
| `init(io: Io, allocator: Allocator) !*Self` | Allocates and initializes a new instance. |
| `deinit(self: *Self) void` | Releases all resources associated with the instance. |
| `complete(self: *Self, value: T) !void` | Fulfills the task with `value`. Safe to call from any thread; a second call is a no-op. |
| `awaitTaskCompletion(self: *Self) !T` | Blocks the calling context until `complete` is called, then returns the value. |

> **Note:** Confirm exact signatures (error sets, whether `init`/`awaitTaskCompletion` are fallible, etc.) against the current source, since generic APIs like this tend to evolve.

## Thread Safety

Internally, `ManualTaskCompletion` guards its state with a `Mutex` and signals waiters with a `Condition` variable. Multiple threads may call `complete` concurrently, and multiple threads may call `awaitTaskCompletion` concurrently; all such calls are safe.

## Contributing

Issues and pull requests are welcome. If you're proposing a behavioral change, please include a short description of the use case it addresses.
