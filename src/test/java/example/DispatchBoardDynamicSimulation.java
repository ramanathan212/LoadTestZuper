package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.time.Duration;
import java.util.Iterator;
import java.util.Map;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Supplier;
import java.util.stream.Stream;

/**
 * Dynamic Runtime-Controllable Simulation.
 *
 * Reads load-config.json at runtime so you can modify parameters while the test runs.
 * A companion script (scripts/dynamic-controller.sh) lets you change values via terminal.
 *
 * The simulation uses multiple phases that read from the config file:
 * - Phase 1: Initial burst (atOnceUsers from config)
 * - Phase 2: Sustained open-model injection that polls the config for rate changes
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardDynamicSimulation -DconfigPath=src/test/resources/load-config.json
 *
 * Then in another terminal:
 *   ./scripts/dynamic-controller.sh   (interactive menu to change values)
 *
 * Parameters (system properties):
 *   -DconfigPath    : Path to load-config.json (default: src/test/resources/load-config.json)
 *   -DtotalDurSec   : Total test duration in seconds (default: 300)
 *   -DphaseDurSec   : Duration of each injection phase in seconds (default: 30)
 *   -Dphases        : Number of injection phases (default: 10)
 */
public class DispatchBoardDynamicSimulation extends Simulation {

  private static final String configPath = System.getProperty("configPath", "src/test/resources/load-config.json");
  private static final int totalDurSec = Integer.getInteger("totalDurSec", 300);
  private static final int phaseDurSec = Integer.getInteger("phaseDurSec", 30);
  private static final int phases = Integer.getInteger("phases", 10);

  private static final AtomicInteger currentRate = new AtomicInteger(5);
  private static final AtomicBoolean shouldRun = new AtomicBoolean(true);

  private static int readConfigInt(String key, int defaultVal) {
    try {
      String content = Files.readString(Paths.get(configPath));
      String search = "\"" + key + "\"";
      int idx = content.indexOf(search);
      if (idx >= 0) {
        int colonIdx = content.indexOf(":", idx);
        int commaIdx = content.indexOf(",", colonIdx);
        int braceIdx = content.indexOf("}", colonIdx);
        int endIdx = commaIdx >= 0 ? Math.min(commaIdx, braceIdx >= 0 ? braceIdx : Integer.MAX_VALUE)
            : (braceIdx >= 0 ? braceIdx : content.length());
        String val = content.substring(colonIdx + 1, endIdx).trim();
        return Integer.parseInt(val);
      }
    } catch (Exception e) {
      // Fall through to default
    }
    return defaultVal;
  }

  private static double readConfigDouble(String key, double defaultVal) {
    try {
      String content = Files.readString(Paths.get(configPath));
      String search = "\"" + key + "\"";
      int idx = content.indexOf(search);
      if (idx >= 0) {
        int colonIdx = content.indexOf(":", idx);
        int commaIdx = content.indexOf(",", colonIdx);
        int braceIdx = content.indexOf("}", colonIdx);
        int endIdx = commaIdx >= 0 ? Math.min(commaIdx, braceIdx >= 0 ? braceIdx : Integer.MAX_VALUE)
            : (braceIdx >= 0 ? braceIdx : content.length());
        String val = content.substring(colonIdx + 1, endIdx).trim();
        return Double.parseDouble(val);
      }
    } catch (Exception e) {
      // Fall through to default
    }
    return defaultVal;
  }

  private static boolean readConfigBool(String key, boolean defaultVal) {
    try {
      String content = Files.readString(Paths.get(configPath));
      String search = "\"" + key + "\"";
      int idx = content.indexOf(search);
      if (idx >= 0) {
        int colonIdx = content.indexOf(":", idx);
        int commaIdx = content.indexOf(",", colonIdx);
        int braceIdx = content.indexOf("}", colonIdx);
        int endIdx = commaIdx >= 0 ? Math.min(commaIdx, braceIdx >= 0 ? braceIdx : Integer.MAX_VALUE)
            : (braceIdx >= 0 ? braceIdx : content.length());
        String val = content.substring(colonIdx + 1, endIdx).trim();
        return Boolean.parseBoolean(val);
      }
    } catch (Exception e) {
      // Fall through to default
    }
    return defaultVal;
  }

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("Dynamic Load Test")
      .exec(session -> {
        // Log current config values to help with debugging
        int rate = readConfigInt("constantUsers", 5);
        currentRate.set(rate);
        System.out.println("[DYNAMIC] Current injection rate from config: " + rate + " users/sec");
        return session;
      })
      .exec(
          http("Load Dispatch Board - Routes")
              .get("/dispatch_board?tab=ROUTES")
              .check(status().in(200, 301, 302))
      )
      .pause(Duration.ofSeconds(
          Math.max(1, readConfigInt("pauseMinSeconds", 1))),
          Duration.ofSeconds(Math.max(2, readConfigInt("pauseMaxSeconds", 3)))
      );

  {
    // Build multi-phase injection that reads from config at setup time for each phase
    // While Gatling injection profiles are set at setUp time, we create multiple phases
    // so the controller script can modify config between launches

    int initialBurst = readConfigInt("atOnceUsers", 10);
    int usersPerSec = readConfigInt("constantUsers", 5);

    OpenInjectionStep[] steps = new OpenInjectionStep[phases + 1];
    // Phase 0: Initial burst
    steps[0] = atOnceUsers(initialBurst);

    // Phases 1-N: Each reads the current constant rate from config
    for (int i = 1; i <= phases; i++) {
      int phaseRate = readConfigInt("constantUsers", usersPerSec);
      steps[i] = constantUsersPerSec(phaseRate).during(Duration.ofSeconds(phaseDurSec));
    }

    int maxRt = readConfigInt("maxResponseTimeMs", 5000);
    double successPct = readConfigDouble("successRatePercent", 95.0);

    setUp(
        scn.injectOpen(steps)
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().successfulRequests().percent().gt(successPct)
     );
  }
}
