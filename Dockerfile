FROM maven:3.9-eclipse-temurin-21 AS builder

WORKDIR /app
COPY pom.xml .
COPY .mvn .mvn
COPY mvnw .
RUN chmod +x mvnw

# Download dependencies first (cached layer)
RUN ./mvnw dependency:resolve -q

# Copy source code
COPY src/ src/

# Pre-compile the test classes
RUN ./mvnw test-compile -q

FROM maven:3.9-eclipse-temurin-21

WORKDIR /app
COPY --from=builder /app /app
COPY --from=builder /root/.m2 /root/.m2
COPY scripts/ scripts/
RUN chmod +x scripts/*.sh mvnw

# Default environment variables (override at runtime)
ENV SIMULATION=example.DispatchBoardAtOnceSimulation
ENV VU=10
ENV DURATION_SEC=60
ENV CONSTANT_USERS=5
ENV RAMP_SEC=10
ENV MAX_USERS=50
ENV SPIKE_USERS=100
ENV CYCLES=3
ENV MAX_RT=5000
ENV SUCCESS_PCT=95.0

# Gatling results directory
VOLUME /app/target/gatling

ENTRYPOINT ["sh", "-c", "\
  case \"$SIMULATION\" in \
    *AtOnce*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -Dvu=$VU -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *ConstantLoad*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -DconstantUsers=$CONSTANT_USERS -DdurationSec=$DURATION_SEC -DrampSec=$RAMP_SEC -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *Spike*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -DspikeUsers=$SPIKE_USERS -Dcycles=$CYCLES -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *RampUp*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -DmaxUsers=$MAX_USERS -DrampDurSec=$DURATION_SEC -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *Chaining*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -Dvu=$VU -DdurationSec=$DURATION_SEC -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *Assertion*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -Dvu=$VU -DdurationSec=$DURATION_SEC -DmaxRt=$MAX_RT -DsuccessPct=$SUCCESS_PCT ;; \
    *Dynamic*) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION -DtotalDurSec=$DURATION_SEC -DphaseDurSec=$RAMP_SEC ;; \
    *) \
      ./mvnw gatling:test -Dgatling.simulationClass=$SIMULATION ;; \
  esac"]
