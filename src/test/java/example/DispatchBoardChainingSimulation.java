package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;

/**
 * Chaining Requests Simulation - Multiple sequential requests simulating real user flow.
 * Simulates: Landing page -> Dispatch Board -> Routes tab -> API calls
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardChainingSimulation -Dvu=20
 *
 * Parameters (system properties):
 *   -Dvu            : Number of virtual users (default: 10)
 *   -DdurationSec   : Test duration in seconds (default: 60)
 *   -DrampSec       : Ramp-up period in seconds (default: 10)
 *   -DmaxRt         : Max acceptable response time in ms (default: 5000)
 *   -DsuccessPct    : Min success rate percentage (default: 95)
 *   -DloopCount     : Number of times each user repeats the flow (default: 3)
 */
public class DispatchBoardChainingSimulation extends Simulation {

  private static final int vu = Integer.getInteger("vu", 10);
  private static final int durationSec = Integer.getInteger("durationSec", 60);
  private static final int rampSec = Integer.getInteger("rampSec", 10);
  private static final int maxRt = Integer.getInteger("maxRt", 5000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "95.0"));
  private static final int loopCount = Integer.getInteger("loopCount", 3);

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  // Chain 1: Initial page load
  private static final ChainBuilder loadHomePage = exec(
      http("1. Load Home Page")
          .get("/")
          .check(status().in(200, 301, 302))
  ).pause(Duration.ofSeconds(1), Duration.ofSeconds(2));

  // Chain 2: Navigate to dispatch board
  private static final ChainBuilder loadDispatchBoard = exec(
      http("2. Load Dispatch Board")
          .get("/dispatch_board")
          .check(status().in(200, 301, 302))
  ).pause(Duration.ofMillis(500), Duration.ofSeconds(1));

  // Chain 3: Switch to Routes tab
  private static final ChainBuilder loadRoutesTab = exec(
      http("3. Load Routes Tab")
          .get("/dispatch_board?tab=ROUTES")
          .check(status().in(200, 301, 302))
  ).pause(Duration.ofSeconds(1), Duration.ofSeconds(3));

  // Chain 4: Simulate API polling (dispatch board typically polls for updates)
  private static final ChainBuilder pollForUpdates = exec(
      http("4. Poll Dispatch Updates")
          .get("/dispatch_board?tab=ROUTES")
          .check(status().in(200, 301, 302))
  ).pause(Duration.ofSeconds(2), Duration.ofSeconds(5));

  // Chain 5: Simulate tab switching back and forth
  private static final ChainBuilder switchTabs = exec(
      http("5. Switch to Jobs Tab")
          .get("/dispatch_board?tab=JOBS")
          .check(status().in(200, 301, 302))
  ).pause(Duration.ofSeconds(1), Duration.ofSeconds(2))
   .exec(
      http("6. Switch Back to Routes Tab")
          .get("/dispatch_board?tab=ROUTES")
          .check(status().in(200, 301, 302))
  );

  private static final ScenarioBuilder scn = scenario("Chained User Flow")
      .exec(loadHomePage)
      .exec(loadDispatchBoard)
      .repeat(loopCount).on(
          exec(loadRoutesTab)
          .exec(pollForUpdates)
          .exec(switchTabs)
      );

  {
    setUp(
        scn.injectOpen(
            rampUsers(vu).during(Duration.ofSeconds(rampSec))
        )
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().successfulRequests().percent().gt(successPct),
         details("3. Load Routes Tab").responseTime().percentile(95).lt(maxRt / 2),
         details("4. Poll Dispatch Updates").successfulRequests().percent().gt(99.0)
     );
  }
}
