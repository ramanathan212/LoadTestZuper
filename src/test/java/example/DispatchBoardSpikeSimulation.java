package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;

/**
 * Spike Load Test - Alternates between low and high traffic bursts.
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardSpikeSimulation -DspikeUsers=100
 *
 * Parameters (system properties):
 *   -DbaseUsers     : Baseline users per second (default: 5)
 *   -DbaseDurSec    : Baseline duration in seconds (default: 30)
 *   -DspikeUsers    : Peak spike users injected at once (default: 100)
 *   -DspikeDurSec   : Spike ramp duration in seconds (default: 10)
 *   -Dcycles        : Number of spike cycles (default: 3)
 *   -DmaxRt         : Max acceptable response time in ms (default: 8000)
 *   -DsuccessPct    : Min success rate percentage (default: 90)
 */
public class DispatchBoardSpikeSimulation extends Simulation {

  private static final int baseUsers = Integer.getInteger("baseUsers", 5);
  private static final int baseDurSec = Integer.getInteger("baseDurSec", 30);
  private static final int spikeUsers = Integer.getInteger("spikeUsers", 100);
  private static final int spikeDurSec = Integer.getInteger("spikeDurSec", 10);
  private static final int cycles = Integer.getInteger("cycles", 3);
  private static final int maxRt = Integer.getInteger("maxRt", 8000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "90.0"));

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("Spike Traffic Pattern")
      .exec(
          http("Load Dispatch Board")
              .get("/dispatch_board?tab=ROUTES")
              .check(status().in(200, 301, 302))
      )
      .pause(Duration.ofMillis(500), Duration.ofSeconds(2));

  {
    // Build spike injection profile dynamically based on cycles
    OpenInjectionStep[] steps = new OpenInjectionStep[cycles * 2];
    for (int i = 0; i < cycles; i++) {
      steps[i * 2] = constantUsersPerSec(baseUsers).during(Duration.ofSeconds(baseDurSec));
      steps[i * 2 + 1] = rampUsers(spikeUsers).during(Duration.ofSeconds(spikeDurSec));
    }

    setUp(
        scn.injectOpen(steps)
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().successfulRequests().percent().gt(successPct)
     );
  }
}
