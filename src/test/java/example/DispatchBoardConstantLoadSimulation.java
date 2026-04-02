package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;

/**
 * Constant/Steady-State Load Test - Sustained traffic over a period.
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardConstantLoadSimulation -DconstantUsers=10 -DdurationSec=120
 *
 * Parameters (system properties):
 *   -DconstantUsers : Users per second (default: 5)
 *   -DdurationSec   : Duration in seconds (default: 60)
 *   -DrampSec       : Ramp-up period in seconds (default: 10)
 *   -DmaxRt         : Max acceptable response time in ms (default: 5000)
 *   -DsuccessPct    : Min success rate percentage (default: 95)
 */
public class DispatchBoardConstantLoadSimulation extends Simulation {

  private static final int constantUsers = Integer.getInteger("constantUsers", 5);
  private static final int durationSec = Integer.getInteger("durationSec", 60);
  private static final int rampSec = Integer.getInteger("rampSec", 10);
  private static final int maxRt = Integer.getInteger("maxRt", 5000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "95.0"));

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("Constant Steady Load")
      .exec(
          http("Load Dispatch Board")
              .get("/dispatch_board?tab=ROUTES")
              .check(status().in(200, 301, 302))
      )
      .pause(Duration.ofSeconds(1), Duration.ofSeconds(3));

  {
    setUp(
        scn.injectOpen(
            rampUsers(constantUsers).during(Duration.ofSeconds(rampSec)),
            constantUsersPerSec(constantUsers).during(Duration.ofSeconds(durationSec))
        )
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().responseTime().percentile(95).lt(maxRt / 2),
         global().successfulRequests().percent().gt(successPct)
     );
  }
}
