import com.sun.net.httpserver.HttpHandler;
import com.sun.net.httpserver.HttpServer;

import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.InetSocketAddress;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.PosixFilePermissions;
import java.util.List;

/**
 * /api/execute and /api/decide against a fake `mq-agent` that records a call.
 *
 * Both start a local program, so a page on another origin must not reach them.
 *
 * Run: javac -d out src/*.java tests/*.java && java -cp out AgentEndpointsTest
 */
public class AgentEndpointsTest {
    private static int failures = 0;

    public static void main(String[] args) throws Exception {
        // HttpURLConnection drops Origin unless told otherwise; a browser sends it.
        System.setProperty("sun.net.http.allowRestrictedHeaders", "true");
        Path dir = Files.createTempDirectory("atlas-one-agent-test");
        Path called = dir.resolve("called");
        Path fake = dir.resolve("mq-agent");
        Files.write(fake, List.of("#!/bin/sh", "echo \"$1\" > '" + called + "'", "echo '{}'"));
        Files.setPosixFilePermissions(fake, PosixFilePermissions.fromString("rwx------"));

        endpoint("/api/execute", new AtlasServer.ExecuteHandler(fake.toString()),
            "{\"goal\":\"g\",\"mode\":\"plan\",\"path\":\"\"}", "plan", called);
        endpoint("/api/decide", new AtlasServer.DecideHandler(fake.toString()),
            "{\"title\":\"t\"}", "decide", called);

        if (failures > 0) {
            System.out.println(failures + " FAILED");
            System.exit(1);
        }
        System.out.println("OK");
    }

    static void endpoint(String path, HttpHandler handler, String body, String command, Path called)
            throws Exception {
        HttpServer server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext(path, handler);
        server.start();
        String base = "http://127.0.0.1:" + server.getAddress().getPort();
        String url = base + path;
        try {
            // text/plain needs no preflight, so a browser sends it from any page.
            refused(path + " text/plain from a foreign page", 403, url, body, "text/plain",
                "https://evil.example", called);
            refused(path + " JSON from a foreign page", 403, url, body, "application/json",
                "https://evil.example", called);
            refused(path + " text/plain without an Origin", 415, url, body, "text/plain", null, called);

            HttpURLConnection preflight = open(url, "OPTIONS", null, "https://evil.example");
            check(path + " preflight is not granted", 405, preflight.getResponseCode());
            check(path + " preflight names no allowed origin", null,
                preflight.getHeaderField("Access-Control-Allow-Origin"));

            accepted(path + " from Atlas One's own page", url, body, base, command, called);
            accepted(path + " from curl", url, body, null, command, called);
        } finally {
            server.stop(0);
        }
    }

    static void refused(String label, int status, String url, String body, String type, String origin,
            Path called) throws Exception {
        check(label + " is refused", status, post(url, body, type, origin));
        check(label + " does not start mq-agent", false, Files.deleteIfExists(called));
    }

    static void accepted(String label, String url, String body, String origin, String command,
            Path called) throws Exception {
        check(label + " is accepted", 200, post(url, body, "application/json", origin));
        check(label + " starts mq-agent", command,
            Files.exists(called) ? Files.readString(called).trim() : "not started");
        Files.deleteIfExists(called);
    }

    static int post(String url, String body, String type, String origin) throws Exception {
        HttpURLConnection conn = open(url, "POST", type, origin);
        conn.setDoOutput(true);
        try (OutputStream os = conn.getOutputStream()) {
            os.write(body.getBytes(StandardCharsets.UTF_8));
        }
        return conn.getResponseCode();
    }

    static HttpURLConnection open(String url, String method, String type, String origin) throws Exception {
        HttpURLConnection conn = (HttpURLConnection) new URL(url).openConnection();
        conn.setRequestMethod(method);
        if (type != null) conn.setRequestProperty("Content-Type", type);
        if (origin != null) conn.setRequestProperty("Origin", origin);
        return conn;
    }

    static void check(String label, Object expected, Object actual) {
        if (expected == null ? actual != null : !expected.equals(actual)) {
            failures++;
            System.out.println("FAIL " + label + ": expected " + expected + ", got " + actual);
        }
    }
}
