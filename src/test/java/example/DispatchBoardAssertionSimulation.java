package example;

import static io.gatling.javaapi.core.CoreDsl.*;
import static io.gatling.javaapi.http.HttpDsl.*;

import io.gatling.javaapi.core.*;
import io.gatling.javaapi.http.*;

import java.time.Duration;

/**
 * Assertion-Heavy Simulation - Comprehensive performance validation.
 * Tests multiple performance thresholds: response times, throughput, error rates.
 *
 * Usage:
 *   ./mvnw gatling:test -Dgatling.simulationClass=example.DispatchBoardAssertionSimulation
 *
 * Parameters (system properties):
 *   -Dvu            : Number of virtual users (default: 20)
 *   -DdurationSec   : Test duration in seconds (default: 120)
 *   -DmaxRt         : Max response time in ms (default: 5000)
 *   -Dp95Rt         : P95 response time threshold in ms (default: 3000)
 *   -Dp99Rt         : P99 response time threshold in ms (default: 4000)
 *   -DmeanRt        : Mean response time threshold in ms (default: 2000)
 *   -DsuccessPct    : Min success rate percentage (default: 95)
 *   -DminRps        : Min requests per second (default: 1)
 */
public class DispatchBoardAssertionSimulation extends Simulation {

  private static final int vu = Integer.getInteger("vu", 20);
  private static final int durationSec = Integer.getInteger("durationSec", 120);
  private static final int maxRt = Integer.getInteger("maxRt", 5000);
  private static final int p95Rt = Integer.getInteger("p95Rt", 3000);
  private static final int p99Rt = Integer.getInteger("p99Rt", 4000);
  private static final int meanRt = Integer.getInteger("meanRt", 2000);
  private static final double successPct = Double.parseDouble(System.getProperty("successPct", "95.0"));
  private static final double minRps = Double.parseDouble(System.getProperty("minRps", "1.0"));

  private static final HttpProtocolBuilder httpProtocol = http
      .baseUrl("https://stagingv3.zuperpro.com")
      .acceptHeader("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
      .acceptEncodingHeader("gzip, deflate")
      .acceptLanguageHeader("en-US,en;q=0.5")
      .userAgentHeader(
          "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36");

  private static final ScenarioBuilder scn = scenario("Assertion Validation Test")
      .exec(
          http("Load Dispatch Board - Routes")
              .get("/dispatch_board?tab=ROUTES")
              .check(
                  status().in(200, 301, 302),
                  responseTimeInMillis().lt(maxRt)
              )
      )
      .pause(Duration.ofSeconds(1), Duration.ofSeconds(3))
      .exec(
          http("Reload Dispatch Board")
              .get("/dispatch_board?tab=ROUTES")
              .check(
                  status().in(200, 301, 302),
                  responseTimeInMillis().lt(maxRt)
              )
      );

  {
    setUp(
        scn.injectOpen(
            rampUsers(vu / 2).during(Duration.ofSeconds(10)),
            constantUsersPerSec(vu).during(Duration.ofSeconds(durationSec)),
            rampUsersPerSec(vu).to(1).during(Duration.ofSeconds(10))
        )
    ).protocols(httpProtocol)
     .assertions(
         // Response time assertions
         global().responseTime().max().lt(maxRt),
         global().responseTime().mean().lt(meanRt),
         global().responseTime().percentile(95).lt(p95Rt),
         global().responseTime().percentile(99).lt(p99Rt),

         // Success rate assertions
         global().successfulRequests().percent().gt(successPct),
         global().failedRequests().percent().lt(100.0 - successPct),

         // Throughput assertions
         global().requestsPerSec().gt(minRps),

         // Per-request assertions
         details("Load Dispatch Board - Routes").responseTime().mean().lt(meanRt),
         details("Reload Dispatch Board").responseTime().mean().lt(meanRt),
         details("Load Dispatch Board - Routes").successfulRequests().percent().gt(successPct),
         details("Reload Dispatch Board").successfulRequests().percent().gt(successPct)
     );
  }
}
