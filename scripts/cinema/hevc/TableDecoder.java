package com.godot.game;

import android.graphics.ImageFormat;
import android.media.*;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.nio.ByteBuffer;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicInteger;

// Independent timelines for the live room, dealer, actor and full-screen transitions.
public final class TableDecoder {
    private static final String TAG = "DPVideo";
    private static final byte[] EMPTY = new byte[0];
    private static final AtomicInteger nextId = new AtomicInteger(1);
    private static final ConcurrentMap<Integer, Session> sessions = new ConcurrentHashMap<>();

    public static int openClip(byte[] bytes, int width, int height, int periodMs, boolean audio) {
        int id = nextId.getAndIncrement();
        Session s = new Session(width, height, periodMs);
        sessions.put(id, s);
        if (audio) new Thread(() -> {
            try { s.decodeAudio(bytes); }
            catch (Exception e) { s.error(e); }
        }, "DPAudio").start();
        new Thread(() -> {
            try { s.decode(bytes, false); }
            catch (Exception first) {
                if (s.cancelled) return;
                if (s.started) { s.error(first); return; }
                Log.w(TAG, "Retry software HEVC", first);
                try { s.decode(bytes, true); } catch (Exception e) { s.error(e); }
            }
        }, TAG).start();
        return id;
    }

    public static void stopClip(int id) {
        Session s = sessions.remove(id);
        if (s != null) s.cancelled = true;
    }

    public static boolean failed(int id) {
        Session s = sessions.get(id);
        return s == null || s.failed;
    }

    public static byte[] audioData(int id) {
        Session s = sessions.get(id);
        if (s == null) return EMPTY;
        byte[] pcm = s.pcm;
        if (pcm != EMPTY) s.pcm = EMPTY;
        return pcm;
    }

    public static byte[] pollFrame(int id, int millis) {
        Session s = sessions.get(id);
        if (s == null) return EMPTY;
        return s.frames.poll(millis * 1000L + 1000);
    }

    // One codec producer and one Godot consumer per session. The consumer
    // has copied the Java bytes into a PackedByteArray by the next poll.
    // Never return the current frame to the producer before that boundary.
    static final class FrameQueue {
        final ArrayBlockingQueue<Frame> ready = new ArrayBlockingQueue<>(3);
        private final ArrayBlockingQueue<byte[]> spare = new ArrayBlockingQueue<>(5);
        private final int length;
        private byte[] delivered = EMPTY;

        FrameQueue(int width, int height) {
            length = width * height * 3 / 2;
        }

        byte[] acquire() {
            byte[] pixels = spare.poll();
            return pixels == null ? new byte[length] : pixels;
        }

        byte[] poll(long dueUs) {
            if (delivered != EMPTY) {
                spare.offer(delivered);
                delivered = EMPTY;
            }
            Frame frame;
            while ((frame = ready.peek()) != null && frame.us <= dueUs) {
                if (delivered != EMPTY) spare.offer(delivered);
                delivered = ready.remove().pixels;
            }
            return delivered;
        }
    }

    static final class Frame {
        final long us;
        final byte[] pixels;
        Frame(long time, byte[] data) { us = time; pixels = data; }
    }

    private static final class Memory extends MediaDataSource {
        final byte[] bytes;
        Memory(byte[] data) { bytes = data; }
        public long getSize() { return bytes.length; }
        public void close() {}
        public int readAt(long pos, byte[] dst, int offset, int size) {
            if (pos < 0 || pos >= bytes.length) return -1;
            int n = Math.min(size, bytes.length - (int)pos);
            System.arraycopy(bytes, (int)pos, dst, offset, n);
            return n;
        }
    }

    private static boolean feed(MediaExtractor src, MediaCodec codec) {
        int in = codec.dequeueInputBuffer(1000);
        if (in < 0) return false;
        ByteBuffer input = codec.getInputBuffer(in);
        input.clear();
        int n = src.readSampleData(input, 0);
        if (n < 0) {
            codec.queueInputBuffer(in, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
            return true;
        }
        codec.queueInputBuffer(in, 0, n, src.getSampleTime(), 0);
        src.advance();
        return false;
    }

    private static final class Session {
        final FrameQueue frames;
        final int width, height, periodMs;
        volatile boolean cancelled, failed, started;
        volatile byte[] pcm = EMPTY;
        Session(int w, int h, int ms) {
            width = w;
            height = h;
            periodMs = ms;
            frames = new FrameQueue(w, h);
        }
        void error(Exception e) {
            if (!cancelled) {
                failed = true;
                cancelled = true;
                Log.e(TAG, "Decode error", e);
            }
        }

        // All embedded audio is stereo AAC-LC, 48 kHz. Decode the short take once
        // and hand the PCM to Godot so game volume and interruption rules still apply.
        void decodeAudio(byte[] bytes) throws Exception {
            MediaExtractor src = new MediaExtractor();
            MediaCodec codec = null;
            try {
                src.setDataSource(new Memory(bytes));
                src.selectTrack(1);
                MediaFormat format = src.getTrackFormat(1);
                codec = MediaCodec.createDecoderByType("audio/mp4a-latm");
                codec.configure(format, null, null, 0);
                codec.start();
                ByteArrayOutputStream data = new ByteArrayOutputStream();
                byte[] packet = new byte[4096];
                MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
                boolean end = false;
                while (!cancelled) {
                    if (!end) end = feed(src, codec);
                    int out = codec.dequeueOutputBuffer(info, 2000);
                    if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        MediaFormat f = codec.getOutputFormat();
                        if (f.getInteger(MediaFormat.KEY_SAMPLE_RATE)!=48000 ||
                                f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)!=2 ||
                                (f.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
                                 f.getInteger(MediaFormat.KEY_PCM_ENCODING)!=AudioFormat.ENCODING_PCM_16BIT))
                            throw new IllegalStateException("Unexpected PCM layout");
                    }
                    if (out < 0) continue;
                    try {
                        if (info.size > 0) {
                            ByteBuffer buf = codec.getOutputBuffer(out);
                            buf.position(info.offset);
                            if (packet.length < info.size) packet = new byte[info.size];
                            buf.get(packet, 0, info.size);
                            data.write(packet, 0, info.size);
                            if (data.size()>8*192000) throw new IllegalStateException("Long AAC track");
                        }
                    } finally { codec.releaseOutputBuffer(out,false); }
                    if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0) break;
                }
                if (!cancelled) {
                    if (data.size()==0) throw new IllegalStateException("Empty AAC");
                    pcm = data.toByteArray();
                }
            } finally {
                if (codec!=null) codec.release();
                src.release();
            }
        }

        void decode(byte[] bytes, boolean software) throws Exception {
            MediaExtractor src = new MediaExtractor();
            MediaCodec codec = null;
            try {
                src.setDataSource(new Memory(bytes));
                src.selectTrack(0);
                MediaFormat format = src.getTrackFormat(0);
                format.setInteger(MediaFormat.KEY_COLOR_FORMAT,
                        MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible);
                if (software) {
                    for (MediaCodecInfo c : new MediaCodecList(MediaCodecList.REGULAR_CODECS).getCodecInfos()) {
                        if (c.isEncoder() || !c.isSoftwareOnly()) continue;
                        for (String type : c.getSupportedTypes()) if ("video/hevc".equals(type)) {
                            codec = MediaCodec.createByCodecName(c.getName());
                            break;
                        }
                        if (codec!=null) break;
                    }
                    if (codec==null) throw new IllegalStateException("No software HEVC");
                } else codec=MediaCodec.createDecoderByType("video/hevc");
                codec.configure(format,null,null,0);
                codec.start();
                Log.i(TAG,codec.getName()+" "+width+"x"+height);
                MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
                boolean end=false;
                long base=0, first=-1;
                byte[] row = new byte[width];
                while (!cancelled) {
                    if (!end) end=feed(src,codec);
                    int out=codec.dequeueOutputBuffer(info,2000);
                    if (out<0) continue;
                    Frame frame=null;
                    try {
                        if (info.size>0) {
                            if (first<0) first=info.presentationTimeUs;
                            try (Image img=codec.getOutputImage(out)) {
                                frame=new Frame(base+info.presentationTimeUs-first,unpack(img,width,height,frames.acquire(),row));
                            }
                        }
                    } finally { codec.releaseOutputBuffer(out,false); }
                    if (frame!=null) {
                        started=true;
                        while (!cancelled && !frames.ready.offer(frame,20,TimeUnit.MILLISECONDS)) {}
                    }
                    if ((info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0) {
                        if (!started) throw new IllegalStateException("Empty HEVC");
                        if (periodMs==0) break;
                        base+=periodMs*1000L;
                        src.seekTo(0,MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
                        codec.flush();
                        end=false;
                    }
                }
            } finally {
                if (codec!=null) codec.release();
                src.release();
            }
        }
    }

    // One R8 texture with full Y above half-width U and V.
    private static byte[] unpack(Image img,int width,int height,byte[] result,byte[] row) {
        android.graphics.Rect rect=img.getCropRect();
        if (img.getFormat()!=ImageFormat.YUV_420_888 || rect.width()!=width || rect.height()!=height)
            throw new IllegalArgumentException("Unexpected decoder layout");
        for (int i=0;i<3;i++) {
            Image.Plane plane=img.getPlanes()[i];
            ByteBuffer data=plane.getBuffer();
            int step=plane.getPixelStride(),stride=plane.getRowStride(),shift=i==0?0:1;
            int w=width>>shift,h=height>>shift;
            int base=data.position()+(rect.top>>shift)*stride+(rect.left>>shift)*step;
            for (int y=0;y<h;y++) {
                int offset=(i==0?y:height+y)*width+(i==2?width/2:0);
                data.position(base+y*stride);
                if (step==1) data.get(result,offset,w);
                else {
                    data.get(row,0,(w-1)*step+1);
                    for (int x=0;x<w;x++) result[offset+x]=row[x*step];
                }
            }
        }
        return result;
    }
}
