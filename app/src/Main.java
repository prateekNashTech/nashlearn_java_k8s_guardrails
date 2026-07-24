import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;

/**
 * Tiny dependency-free HTTP server used as the demo Java workload.
 *
 * GET /        -> reports how the JVM sees its container: max heap, CPUs,
 *                 user, and JAVA_TOOL_OPTIONS. This is how the audience can
 *                 SEE the Kyverno mutation (heap jumps from ~25% to ~75% of
 *                 the container memory limit).
 * GET /healthz -> "ok" (target for liveness/readiness probes)
 */
public class Main {

    public static void main(String[] args) throws IOException {
        HttpServer server = HttpServer.create(new InetSocketAddress(8080), 0);
        server.createContext("/healthz", ex -> respond(ex, 200, "ok\n"));
        server.createContext("/", ex -> respond(ex, 200, info()));
        server.start();
        System.out.println("knolx java demo listening on :8080");
        System.out.println(info());
    }

    static String info() {
        Runtime rt = Runtime.getRuntime();
        long maxHeapMiB = rt.maxMemory() / (1024 * 1024);
        return String.join("\n",
                "knolx java demo — how the JVM sees its container",
                "-------------------------------------------------",
                "java.version      = " + System.getProperty("java.version"),
                "user.name         = " + System.getProperty("user.name"),
                "cpus visible      = " + rt.availableProcessors(),
                "max heap          = " + maxHeapMiB + " MiB",
                "JAVA_TOOL_OPTIONS = " + System.getenv().getOrDefault("JAVA_TOOL_OPTIONS", "(not set — default heap is ~25% of the memory limit)"),
                "");
    }

    static void respond(HttpExchange ex, int status, String body) throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        ex.getResponseHeaders().set("Content-Type", "text/plain; charset=utf-8");
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream os = ex.getResponseBody()) {
            os.write(bytes);
        }
    }
}
