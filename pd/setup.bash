#!/usr/bin/env bash

# Set path to ASAP7 PDK
export PDK_DIR="/clear/apps/rvr/pdk"

# Set license server address (LM_LICENSE_FILE)
# This sources the address from an ELEC 422 setup script - we don't want the address to be publicly available!
# If this fails at any point, talk to Dr. Joseph Cavallaro, the professor for ELEC 422
eval "$(sed -n '35p' /clear/courses/elec422/setup_elec422.ic251.sh)"

# Tool aliases
alias genus='/clear/apps/cadence-2025/rhel9/DDI251/bin/genus'
alias innovus='/clear/apps/cadence-2025/rhel9/DDI251/bin/innovus'
