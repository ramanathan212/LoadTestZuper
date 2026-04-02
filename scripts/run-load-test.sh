#!/usr/bin/env bash
#
# Load Test Runner - Execute any Gatling simulation with configurable parameters.
#
# Usage:
#   ./scripts/run-load-test.sh                    # Interactive menu
#   ./scripts/run-load-test.sh atonce 50          # AtOnce with 50 users
#   ./scripts/run-load-test.sh constant 10 120    # Constant 10 users/sec for 120s
#   ./scripts/run-load-test.sh spike 100          # Spike to 100 users
#   ./scripts/run-load-test.sh rampup 200         # Ramp to 200 users
#   ./scripts/run-load-test.sh chaining 20        # Chain requests with 20 users
#   ./scripts/run-load-test.sh assertion          # Run assertion checks
#   ./scripts/run-load-test.sh dynamic            # Dynamic (runtime controllable)
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

MVNW="./mvnw"

run_simulation() {
  local sim_class="$1"
  shift
  local extra_args="$*"

  echo "============================================"
  echo "  Running: $sim_class"
  echo "  Parameters: $extra_args"
  echo "============================================"
  echo ""

  $MVNW gatling:test -Dgatling.simulationClass="$sim_class" $extra_args
}

interactive_menu() {
  echo "============================================"
  echo "  Gatling Load Test Runner"
  echo "  Target: https://stagingv3.zuperpro.com/dispatch_board?tab=ROUTES"
  echo "============================================"
  echo ""
  echo "Available Simulations:"
  echo ""
  echo "  1) AtOnce Burst Load"
  echo "     - All users hit simultaneously"
  echo "     - Good for: capacity testing, instant spike"
  echo ""
  echo "  2) Constant Steady Load"
  echo "     - Sustained traffic over time"
  echo "     - Good for: endurance testing, baseline performance"
  echo ""
  echo "  3) Spike Test"
  echo "     - Alternating low/high traffic"
  echo "     - Good for: resilience testing, auto-scaling validation"
  echo ""
  echo "  4) Ramp-Up Stress Test"
  echo "     - Gradually increasing load"
  echo "     - Good for: finding breaking points"
  echo ""
  echo "  5) Chaining Requests"
  echo "     - Multi-step user flow"
  echo "     - Good for: realistic user journey testing"
  echo ""
  echo "  6) Assertion Validation"
  echo "     - Comprehensive performance checks"
  echo "     - Good for: CI/CD gate, SLA validation"
  echo ""
  echo "  7) Dynamic (Runtime Controllable)"
  echo "     - Modify load while test runs"
  echo "     - Good for: exploratory testing, manual tuning"
  echo ""

  read -rp "Select simulation (1-7): " sim_choice

  case "$sim_choice" in
    1)
      read -rp "Number of users [10]: " vu
      vu="${vu:-10}"
      run_simulation "example.DispatchBoardAtOnceSimulation" "-Dvu=$vu"
      ;;
    2)
      read -rp "Users per second [5]: " rate
      rate="${rate:-5}"
      read -rp "Duration in seconds [60]: " dur
      dur="${dur:-60}"
      run_simulation "example.DispatchBoardConstantLoadSimulation" "-DconstantUsers=$rate -DdurationSec=$dur"
      ;;
    3)
      read -rp "Spike peak users [100]: " spike
      spike="${spike:-100}"
      read -rp "Number of spike cycles [3]: " cycles
      cycles="${cycles:-3}"
      run_simulation "example.DispatchBoardSpikeSimulation" "-DspikeUsers=$spike -Dcycles=$cycles"
      ;;
    4)
      read -rp "Max users [50]: " maxu
      maxu="${maxu:-50}"
      read -rp "Ramp duration in seconds [120]: " ramp
      ramp="${ramp:-120}"
      run_simulation "example.DispatchBoardRampUpSimulation" "-DmaxUsers=$maxu -DrampDurSec=$ramp"
      ;;
    5)
      read -rp "Number of users [10]: " vu
      vu="${vu:-10}"
      read -rp "Loop count [3]: " loops
      loops="${loops:-3}"
      run_simulation "example.DispatchBoardChainingSimulation" "-Dvu=$vu -DloopCount=$loops"
      ;;
    6)
      read -rp "Number of users [20]: " vu
      vu="${vu:-20}"
      read -rp "Duration in seconds [120]: " dur
      dur="${dur:-120}"
      run_simulation "example.DispatchBoardAssertionSimulation" "-Dvu=$vu -DdurationSec=$dur"
      ;;
    7)
      read -rp "Total duration in seconds [300]: " dur
      dur="${dur:-300}"
      read -rp "Phase duration in seconds [30]: " phase
      phase="${phase:-30}"
      echo ""
      echo ">>> Starting Dynamic simulation..."
      echo ">>> Open another terminal and run: ./scripts/dynamic-controller.sh"
      echo ">>> to modify load parameters in real-time."
      echo ""
      run_simulation "example.DispatchBoardDynamicSimulation" "-DtotalDurSec=$dur -DphaseDurSec=$phase"
      ;;
    *)
      echo "Invalid selection."
      exit 1
      ;;
  esac
}

# Handle command-line arguments for non-interactive mode
if [[ $# -ge 1 ]]; then
  case "$1" in
    atonce)
      vu="${2:-10}"
      run_simulation "example.DispatchBoardAtOnceSimulation" "-Dvu=$vu"
      ;;
    constant)
      rate="${2:-5}"
      dur="${3:-60}"
      run_simulation "example.DispatchBoardConstantLoadSimulation" "-DconstantUsers=$rate -DdurationSec=$dur"
      ;;
    spike)
      spike="${2:-100}"
      cycles="${3:-3}"
      run_simulation "example.DispatchBoardSpikeSimulation" "-DspikeUsers=$spike -Dcycles=$cycles"
      ;;
    rampup)
      maxu="${2:-50}"
      ramp="${3:-120}"
      run_simulation "example.DispatchBoardRampUpSimulation" "-DmaxUsers=$maxu -DrampDurSec=$ramp"
      ;;
    chaining)
      vu="${2:-10}"
      loops="${3:-3}"
      run_simulation "example.DispatchBoardChainingSimulation" "-Dvu=$vu -DloopCount=$loops"
      ;;
    assertion)
      vu="${2:-20}"
      dur="${3:-120}"
      run_simulation "example.DispatchBoardAssertionSimulation" "-Dvu=$vu -DdurationSec=$dur"
      ;;
    dynamic)
      dur="${2:-300}"
      phase="${3:-30}"
      run_simulation "example.DispatchBoardDynamicSimulation" "-DtotalDurSec=$dur -DphaseDurSec=$phase"
      ;;
    *)
      echo "Unknown simulation type: $1"
      echo "Available: atonce, constant, spike, rampup, chaining, assertion, dynamic"
      exit 1
      ;;
  esac
else
  interactive_menu
fi
