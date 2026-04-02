#!/usr/bin/env bash
#
# Dynamic Load Test Controller
# Modify load-config.json while Gatling tests are running.
# Run this in a separate terminal while your load test is active.
#
# Usage: ./scripts/dynamic-controller.sh [config-path]
#

set -euo pipefail

CONFIG_PATH="${1:-src/test/resources/load-config.json}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

if [[ ! "$CONFIG_PATH" = /* ]]; then
  CONFIG_PATH="$PROJECT_DIR/$CONFIG_PATH"
fi

if [[ ! -f "$CONFIG_PATH" ]]; then
  echo "ERROR: Config file not found: $CONFIG_PATH"
  exit 1
fi

show_current_config() {
  echo ""
  echo "=== Current Load Config ==="
  cat "$CONFIG_PATH"
  echo ""
  echo "==========================="
}

update_json_int() {
  local key="$1"
  local value="$2"
  # Use sed for in-place update (macOS compatible)
  if [[ "$(uname)" == "Darwin" ]]; then
    sed -i '' "s/\"$key\": *[0-9]*/\"$key\": $value/" "$CONFIG_PATH"
  else
    sed -i "s/\"$key\": *[0-9]*/\"$key\": $value/" "$CONFIG_PATH"
  fi
  echo "Updated $key to $value"
}

update_json_float() {
  local key="$1"
  local value="$2"
  if [[ "$(uname)" == "Darwin" ]]; then
    sed -i '' "s/\"$key\": *[0-9.]*/\"$key\": $value/" "$CONFIG_PATH"
  else
    sed -i "s/\"$key\": *[0-9.]*/\"$key\": $value/" "$CONFIG_PATH"
  fi
  echo "Updated $key to $value"
}

update_json_bool() {
  local key="$1"
  local value="$2"
  if [[ "$(uname)" == "Darwin" ]]; then
    sed -i '' "s/\"$key\": *[a-z]*/\"$key\": $value/" "$CONFIG_PATH"
  else
    sed -i "s/\"$key\": *[a-z]*/\"$key\": $value/" "$CONFIG_PATH"
  fi
  echo "Updated $key to $value"
}

echo "============================================"
echo "  Gatling Dynamic Load Test Controller"
echo "============================================"
echo "Config file: $CONFIG_PATH"
echo ""
echo "Use this to modify load test parameters"
echo "while the test is running."
echo ""

while true; do
  show_current_config

  echo "Options:"
  echo "  1) Change atOnceUsers (burst users)"
  echo "  2) Change constantUsers (users/sec)"
  echo "  3) Change constantDurationSeconds"
  echo "  4) Change rampUsers"
  echo "  5) Change rampDurationSeconds"
  echo "  6) Change spikeBaseUsers"
  echo "  7) Change spikePeakUsers"
  echo "  8) Change spikePeakDurationSeconds"
  echo "  9) Change maxResponseTimeMs"
  echo " 10) Change successRatePercent"
  echo " 11) Change pauseMinSeconds"
  echo " 12) Change pauseMaxSeconds"
  echo " 13) Set preset: LOW load (2 users/sec)"
  echo " 14) Set preset: MEDIUM load (10 users/sec)"
  echo " 15) Set preset: HIGH load (50 users/sec)"
  echo " 16) Set preset: EXTREME load (200 users/sec)"
  echo " 17) Stop test (set running=false)"
  echo " 18) Resume test (set running=true)"
  echo "  q) Quit controller"
  echo ""

  read -rp "Select option: " choice

  case "$choice" in
    1)
      read -rp "Enter new atOnceUsers value: " val
      update_json_int "atOnceUsers" "$val"
      ;;
    2)
      read -rp "Enter new constantUsers value: " val
      update_json_int "constantUsers" "$val"
      ;;
    3)
      read -rp "Enter new constantDurationSeconds: " val
      update_json_int "constantDurationSeconds" "$val"
      ;;
    4)
      read -rp "Enter new rampUsers value: " val
      update_json_int "rampUsers" "$val"
      ;;
    5)
      read -rp "Enter new rampDurationSeconds: " val
      update_json_int "rampDurationSeconds" "$val"
      ;;
    6)
      read -rp "Enter new spikeBaseUsers value: " val
      update_json_int "spikeBaseUsers" "$val"
      ;;
    7)
      read -rp "Enter new spikePeakUsers value: " val
      update_json_int "spikePeakUsers" "$val"
      ;;
    8)
      read -rp "Enter new spikePeakDurationSeconds: " val
      update_json_int "spikePeakDurationSeconds" "$val"
      ;;
    9)
      read -rp "Enter new maxResponseTimeMs: " val
      update_json_int "maxResponseTimeMs" "$val"
      ;;
    10)
      read -rp "Enter new successRatePercent (e.g. 95.0): " val
      update_json_float "successRatePercent" "$val"
      ;;
    11)
      read -rp "Enter new pauseMinSeconds: " val
      update_json_int "pauseMinSeconds" "$val"
      ;;
    12)
      read -rp "Enter new pauseMaxSeconds: " val
      update_json_int "pauseMaxSeconds" "$val"
      ;;
    13)
      update_json_int "atOnceUsers" "2"
      update_json_int "constantUsers" "2"
      update_json_int "spikeBaseUsers" "1"
      update_json_int "spikePeakUsers" "10"
      echo ">>> Preset LOW applied"
      ;;
    14)
      update_json_int "atOnceUsers" "10"
      update_json_int "constantUsers" "10"
      update_json_int "spikeBaseUsers" "5"
      update_json_int "spikePeakUsers" "50"
      echo ">>> Preset MEDIUM applied"
      ;;
    15)
      update_json_int "atOnceUsers" "50"
      update_json_int "constantUsers" "50"
      update_json_int "spikeBaseUsers" "20"
      update_json_int "spikePeakUsers" "200"
      echo ">>> Preset HIGH applied"
      ;;
    16)
      update_json_int "atOnceUsers" "200"
      update_json_int "constantUsers" "200"
      update_json_int "spikeBaseUsers" "100"
      update_json_int "spikePeakUsers" "500"
      echo ">>> Preset EXTREME applied"
      ;;
    17)
      update_json_bool "running" "false"
      echo ">>> Test stop signal sent"
      ;;
    18)
      update_json_bool "running" "true"
      echo ">>> Test resume signal sent"
      ;;
    q|Q)
      echo "Exiting controller."
      exit 0
      ;;
    *)
      echo "Invalid option. Try again."
      ;;
  esac

  echo ""
  sleep 0.5
done
