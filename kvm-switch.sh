#!/bin/zsh
# Switch keyboard/mouse sharing between two Macs from Synergy 3 to Deskflow (and back).
# Run it on the client Mac; the server Mac is reached over SSH. With no argument it only prints status.
#   kvm-switch.sh status     same as no argument
#   kvm-switch.sh deskflow   stop Synergy on both Macs (disable + bootout its LaunchAgent), start Deskflow
#   kvm-switch.sh synergy    quit Deskflow and bring Synergy back (rollback)
# While switching, the client Mac has no shared keyboard/mouse: answer its permission prompts via
# Screen Sharing from the other Mac, or with a local keyboard.
#
# Settings (environment variables):
#   KVM_REMOTE          SSH host alias of the other Mac (required)
#   DESKFLOW_JOB        LaunchAgent label that opens Deskflow at login (default local.deskflow,
#                       see launchd/local.deskflow.plist)
#   SYNERGY_EXTRA_JOB   optional label of your own job tied to Synergy on this Mac (e.g. a nightly
#                       restart); it is stopped together with Synergy and restored on rollback
set -u
MODE=${1:-status}
REMOTE=${KVM_REMOTE:?set KVM_REMOTE to the SSH alias of the other Mac}
SYN=com.symless.synergy3
DF=${DESKFLOW_JOB:-local.deskflow}
EXTRA=${SYNERGY_EXTRA_JOB:-}
for v in "$DF" "$EXTRA"; do
  [[ -z $v || $v =~ '^[A-Za-z0-9._-]+$' ]] || { print -u2 "invalid launchd label: $v"; exit 2; }
done

remote() { ssh -o ConnectTimeout=5 -o BatchMode=yes -- "$REMOTE" "$1"; }

# Check everything a switch needs before touching anything: if a check fails, nothing is changed.
# Once the checks pass, later steps are not verified one by one (see Known limitations in README).
preflight() {
  local need=$1 ok=1
  remote true || { print -u2 "cannot ssh to $REMOTE non-interactively (set up key login first)"; return 1; }
  local check="test -d /Applications/$need.app || echo 'missing /Applications/$need.app'"
  if [[ $need == Deskflow ]]; then
    check="$check; test -f ~/Library/LaunchAgents/$DF.plist || echo 'missing ~/Library/LaunchAgents/$DF.plist'"
  else
    check="$check; test -f ~/Library/LaunchAgents/$SYN.plist || echo 'missing ~/Library/LaunchAgents/$SYN.plist'"
  fi
  local here there
  here=$(eval "$check")
  there=$(remote "$check") || { print -u2 "check on $REMOTE failed; nothing was changed."; return 1; }
  [[ -n $here ]] && { print -u2 "local: $here"; ok=0; }
  [[ -n $there ]] && { print -u2 "$REMOTE: $there"; ok=0; }
  (( ok )) || print -u2 "nothing was changed."
  (( ok ))
}

status() {
  print "== local";  pgrep -lx synergy-core; pgrep -lf 'Deskflow.app/Contents/MacOS'; launchctl print-disabled gui/$(id -u) | grep -E "$SYN|$DF"
  print "== $REMOTE"; remote "pgrep -lx synergy-core; pgrep -lf 'Deskflow.app/Contents/MacOS'; launchctl print-disabled gui/\$(id -u) | grep -E '$SYN|$DF'"
}

stop_synergy='launchctl disable gui/$(id -u)/'$SYN'; launchctl bootout gui/$(id -u)/'$SYN' 2>/dev/null; pkill -f /Applications/Synergy.app/ 2>/dev/null; sleep 1; pgrep -x synergy-core && echo "warning: synergy-core is still running" || echo "Synergy stopped"'
start_synergy='launchctl disable gui/$(id -u)/'$DF'; launchctl bootout gui/$(id -u)/'$DF' 2>/dev/null; pkill -f /Applications/Deskflow.app/ 2>/dev/null; sleep 1; launchctl enable gui/$(id -u)/'$SYN'; launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/'$SYN'.plist 2>/dev/null; sleep 3; pgrep -x synergy-core >/dev/null && echo "Synergy started" || echo "Synergy not up yet; wait or open Synergy.app"'
enable_df='launchctl enable gui/$(id -u)/'$DF'; launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/'$DF'.plist 2>/dev/null; open -a /Applications/Deskflow.app'

case $MODE in
  deskflow)
    preflight Deskflow || exit 1
    [[ -n $EXTRA ]] && { launchctl disable gui/$(id -u)/$EXTRA; launchctl bootout gui/$(id -u)/$EXTRA 2>/dev/null; }
    print "local:";   eval "$stop_synergy"
    print "$REMOTE:"; remote "$stop_synergy"
    remote "$enable_df"
    eval "$enable_df"
    print "Deskflow opened on both Macs. First run: grant Accessibility on both (the server also needs Input Monitoring), and confirm the server's certificate fingerprint on the client."
    ;;
  synergy)
    preflight Synergy || exit 1
    print "$REMOTE:"; remote "$start_synergy"
    print "local:";   eval "$start_synergy"
    [[ -n $EXTRA ]] && { launchctl enable gui/$(id -u)/$EXTRA; launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/$EXTRA.plist 2>/dev/null; }
    print "Back on Synergy."
    ;;
  status) status ;;
  *) print -u2 "usage: kvm-switch.sh [status|deskflow|synergy]"; exit 2 ;;
esac
