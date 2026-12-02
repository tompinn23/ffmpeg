import java.io.IOException;
import java.io.Reader;
import java.lang.foreign.Arena;
import java.lang.foreign.FunctionDescriptor;
import java.lang.foreign.Linker;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.SymbolLookup;
import java.lang.invoke.MethodHandle;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Optional;
import java.util.Properties;

import static java.lang.foreign.ValueLayout.ADDRESS;
import static java.lang.foreign.ValueLayout.JAVA_INT;

/**
 * Sanity-checks a natives build directory: loads the libs in manifest order through FFM,
 * checks the runtime versions match the manifest, and makes a couple of real calls.
 *
 *   java --enable-native-access=ALL-UNNAMED smoke/Smoke.java build/dist/linux-x86_64
 */
public class Smoke {

    static final Linker LINKER = Linker.nativeLinker();

    public static void main(String[] args) throws Throwable {
        Path dir = Path.of(args.length > 0 ? args[0] : ".");
        Properties manifest = new Properties();
        try (Reader r = Files.newBufferedReader(dir.resolve("natives.properties"))) {
            manifest.load(r);
        }
        System.out.println("FFmpeg " + manifest.getProperty("ffmpeg.version") + " / " + manifest.getProperty("platform"));

        SymbolLookup lookup = name -> Optional.empty();
        for (String lib : manifest.getProperty("libs").split(",")) {
            lookup = SymbolLookup.libraryLookup(dir.resolve(lib).toAbsolutePath(), Arena.global()).or(lookup);
            System.out.println("  loaded " + lib);
        }

        int failures = 0;
        for (String name : new String[]{"avutil", "avcodec", "avformat"}) {
            int version = (int) handle(lookup, name + "_version", FunctionDescriptor.of(JAVA_INT)).invokeExact();
            int major = version >>> 16;
            int expected = Integer.parseInt(manifest.getProperty(name + ".major"));
            String status = major == expected ? "ok" : "MISMATCH (manifest says " + expected + ")";
            System.out.printf("  %-8s %d.%d.%d  %s%n", name, major, (version >>> 8) & 0xff, version & 0xff, status);
            if (major != expected) failures++;
        }

        MethodHandle configuration = handle(lookup, "avformat_configuration", FunctionDescriptor.of(ADDRESS));
        String config = cString((MemorySegment) configuration.invokeExact());
        System.out.println("  configuration: " + config);
        if (config.contains("--enable-gpl")) {
            System.out.println("  FAIL: build is GPL");
            failures++;
        }

        MethodHandle findInputFormat = handle(lookup, "av_find_input_format", FunctionDescriptor.of(ADDRESS, ADDRESS));
        MethodHandle findDecoder = handle(lookup, "avcodec_find_decoder_by_name", FunctionDescriptor.of(ADDRESS, ADDRESS));
        try (Arena local = Arena.ofConfined()) {
            for (String demuxer : new String[]{"matroska", "mov", "mpegts", "avi", "flac", "mp3"}) {
                boolean found = !((MemorySegment) findInputFormat.invokeExact(local.allocateFrom(demuxer))).equals(MemorySegment.NULL);
                System.out.printf("  demuxer %-9s %s%n", demuxer, found ? "ok" : "MISSING");
                if (!found) failures++;
            }
            for (String decoder : new String[]{"h264", "hevc", "aac", "ac3", "subrip"}) {
                boolean found = !((MemorySegment) findDecoder.invokeExact(local.allocateFrom(decoder))).equals(MemorySegment.NULL);
                System.out.printf("  decoder %-9s %s%n", decoder, found ? "ok" : "MISSING");
                if (!found) failures++;
            }
        }

        if (failures > 0) {
            System.out.println("FAILED (" + failures + ")");
            System.exit(1);
        }
        System.out.println("OK");
    }

    static MethodHandle handle(SymbolLookup lookup, String name, FunctionDescriptor fd) {
        return LINKER.downcallHandle(lookup.find(name).orElseThrow(() -> new IllegalStateException("missing symbol " + name)), fd);
    }

    static String cString(MemorySegment ptr) {
        return ptr.reinterpret(Long.MAX_VALUE).getString(0);
    }
}
