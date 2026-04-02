package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;

/**
 * Ramp-Up / Stress Test - Gradually increases load to find breaking point.
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardRampUpSimulation -DmaxUsers=200
 *
 * Parameters (system properties):
 *   -DmaxUsers      : Maximum users to ramp up to (default: 50)
 *   -DrampDurSec    : Ramp-up duration in seconds (default: 120)
 *   -DholdDurSec    : Hold at peak duration in seconds (default: 60)
 *   -DmaxRt         : Max acceptable response time in ms (default: 5000)
 *   -DsuccessPct    : Min success rate percentage (default: 95)
 */
public class DispatchBoardRampUpSimulation extends Simulation {

  private static final int maxUsers = Integer.getInteger("maxUsers", 50);
  private static final int rampDurSec = Integer.getInteger("rampDurSec", 120);
  private static final int holdDurSec = Integer.getInteger("holdDurSec", 60);
  private static final int maxRt = Integer.getInteger("maxRt", 5000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "95.0"));

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("Gradual Ramp-Up Stress Test")
      .exec(
          http("Load Dispatch Board")
              .get("/dispatch_board?tab=ROUTES")
              .check(status().in(200, 301, 302))
      )
      .pause(Duration.ofSeconds(1), Duration.ofSeconds(2));

  {
    setUp(
        scn.injectOpen(
            // Phase 1: Warm up with a few users
            rampUsers(5).during(Duration.ofSeconds(10)),
            // Phase 2: Gradually ramp up to max
            rampUsersPerSec(1).to(maxUsers).during(Duration.ofSeconds(rampDurSec)),
            // Phase 3: Hold at peak load
            constantUsersPerSec(maxUsers).during(Duration.ofSeconds(holdDurSec)),
            // Phase 4: Ramp down
            rampUsersPerSec(maxUsers).to(1).during(Duration.ofSeconds(30))
        )
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().responseTime().mean().lt(maxRt / 2),
         global().responseTime().percentile(99).lt(maxRt),
         global().successfulRequests().percent().gt(successPct),
         global().requestsPerSec().gt(1.0)
     );
  }
}
