package com.godot.game;

import java.util.Collections;
import java.util.IdentityHashMap;
import java.util.Set;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

// JVM-only regression for the Android decoder hand-off. No playback or Android device required.
public final class FrameQueueTest {
    private static void check(boolean ok) {
        if (!ok) throw new AssertionError();
    }

    private static TableDecoder.Frame frame(TableDecoder.FrameQueue queue, int i) {
        byte[] data = queue.acquire();
        check(data.length == 96 * 64 * 3 / 2);
        java.util.Arrays.fill(data, (byte) i);
        return new TableDecoder.Frame(i * 40000L, data);
    }

    public static void main(String[] args) throws Exception {
        TableDecoder.FrameQueue q = new TableDecoder.FrameQueue(96, 64);
        TableDecoder.FrameQueue other = new TableDecoder.FrameQueue(96, 64);
        for (int i = 1; i <= 3; i++) check(q.ready.offer(frame(q, i)));
        check(q.ready.remainingCapacity() == 0);
        check(q.poll(39999L).length == 0);
        check(q.poll(80000L)[0] == 2);
        check(q.poll(80001L).length == 0);
        check(q.poll(120000L)[0] == 3);
        check(q.poll(190000L).length == 0);
        check(other.poll(190000L).length == 0);
        Set<byte[]> allocations = Collections.newSetFromMap(new IdentityHashMap<>());
        AtomicReference<Throwable> failure = new AtomicReference<>();
        int count = 20000;
        Thread producer = new Thread(() -> {
            try {
                for (int i = 1; i <= count; i++) {
                    TableDecoder.Frame f = frame(q, i);
                    allocations.add(f.pixels);
                    check(q.ready.offer(f, 3, TimeUnit.SECONDS));
                }
            } catch (Throwable t) {
                failure.set(t);
            }
        });
        producer.start();
        long limit = System.nanoTime() + TimeUnit.SECONDS.toNanos(25);
        for (int i = 1; i <= count; i++) {
            byte[] data;
            do {
                check(failure.get() == null && System.nanoTime() < limit);
                data = q.poll(i * 40000L);
                if (data.length == 0) Thread.yield();
            } while (data.length == 0);
            if (i % 7 == 0) Thread.yield();
            for (byte b : data) check(b == (byte) i);
        }
        producer.join(5000);
        check(!producer.isAlive() && failure.get() == null);
        check(allocations.size() <= 5);
        System.out.println("PASS frames=" + count + " distinct_pixel_arrays=" + allocations.size()
                + " depth=3 timestamps/late-drop/isolation/ownership");
    }
}
