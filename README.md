# ManualTaskCompletion

A thread-safe, I/O-aware primitive for Zig that allows one part of your program to asynchronously wait for a value to be produced by another part of the program.

## Overview

`ManualTaskCompletion` is designed for scenarios where a task's completion is not triggered by a native system event, but by manual intervention or business logic. It provides:

*   **Synchronization:** Uses Mutex and Condition variables to handle blocking waits efficiently.
*   **Idempotency:** Once a task is completed, subsequent completion attempts are safely ignored.
*   **Async/Evented I/O:** Fully compatible with Zig's `std.Io` interface.
*   **Memory Managed:** Uses a provided allocator for lifecycle management.

## Installation

Add this file to your project and import it as a module.

## Usage Example (Multi-threaded)

Here is how you can use `ManualTaskCompletion` across multiple threads, where a background worker thread performs a task and fulfills the completion primitive while the main thread safely waits for the result:

```zig
const std = @import("std");
const Io = std.Io;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    // Initialize your Io handle
    const io: Io = .{};

    // Create a ManualTaskCompletion instance that resolves to an i32 value
    const Task = ManualTaskCompletion(i32);
    const task = try Task.init(io, allocator);
    defer task.deinit();

    // Define a worker context
    const WorkerContext = struct {
        task: *Task,
        io: Io,

        fn run(ctx: @This()) void {
            // Simulate some intensive background work
            std.debug.print("Background worker starting work...\n", .{});
            
            // Using standard sleep or actual work logic here
            std.time.sleep(100 * std.time.ns_per_ms);

            // Complete the task with a final result
            ctx.task.complete(999) catch |err| {
                std.debug.print("Failed to complete task: {}\n", .{err});
            };
            
            std.debug.print("Background worker completed the task.\n", .{});
        }
    };

    // Spawn a background thread
    const thread = try std.Thread.spawn(.{}, WorkerContext.run, .{
        WorkerContext{ .task = task, .io = io },
    });

    std.debug.print("Main thread waiting for task completion...\n", .{});

    // Await the completion of the task (blocks efficiently using the condition variable)
    const result = try task.awaitTaskCompletion();
    
    std.debug.print("Task finished successfully with result: {}\n", .{result});

    // Clean up the thread
    thread.join();
}