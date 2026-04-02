package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

/**
 * Burst/Spike Load Test - All users hit the dispatch board simultaneously.
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardAtOnceSimulation -Dvu=50
 *
 * Parameters (system properties):
 *   -Dvu        : Number of virtual users to inject at once (default: 10)
 *   -DmaxRt     : Max acceptable response time in ms (default: 5000)
 *   -DsuccessPct: Min success rate percentage (default: 95)
 */
public class DispatchBoardAtOnceSimulation extends Simulation {

  private static final int vu = Integer.getInteger("vu", 10);
  private static final int maxRt = Integer.getInteger("maxRt", 5000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "95.0"));

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("AtOnce Burst Load")
      .exec(
          http("Load Dispatch Board")
              .get("/dispatch_board?tab=ROUTES")
              .check(status().in(200, 301, 302))
      );

  {
    setUp(
        scn.injectOpen(atOnceUsers(vu))
    ).protocols(httpProtocol)
     .assertions(
         global().responseTime().max().lt(maxRt),
         global().successfulRequests().percent().gt(successPct)
     );
  }
}
