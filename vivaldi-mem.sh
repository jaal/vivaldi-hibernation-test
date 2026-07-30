#!/bin/zsh
# Measure whether Vivaldi's tab hibernation actually frees memory.
#
#   ./vivaldi-mem.sh before   # snapshot with all tabs loaded
#   <hibernate background tabs in Vivaldi, wait ~10s>
#   ./vivaldi-mem.sh after    # snapshot + comparison
#
# Metric: RSS of every Vivaldi process, split into renderers (one per tab
# process group) vs everything else (browser, GPU, network, utilities).
# Hibernation kills renderer processes, so both the renderer count and the
# renderer RSS total should drop. RSS double-counts shared framework pages,
# so treat the numbers as relative, not as "MB returned to the OS".

set -e
DIR="${0:A:h}"
LABEL="${1:?usage: vivaldi-mem.sh before|after}"
SNAP="$DIR/vivaldi-snapshot-$LABEL.txt"

snapshot() {
  ps -Ao pid,rss,command \
    | grep '[V]ivaldi.app/Contents' \
    | awk '{
        pid=$1; rss=$2;
        type = /Helper \(Renderer\)/ ? "renderer" : "other";
        # pull the --type= / tab title hint if present
        print type, pid, rss;
      }'
}

summarize() {  # $1 = snapshot file
  awk '
    { rss[$1] += $3; n[$1]++ }
    END {
      printf "%d %d %d %d\n", n["renderer"], rss["renderer"], n["other"], rss["other"];
    }' "$1"
}

snapshot > "$SNAP"
read R_N R_RSS O_N O_RSS <<< "$(summarize "$SNAP")"

mb() { echo "scale=1; $1/1024" | bc; }

echo "=== $LABEL ==="
echo "renderer processes : $R_N"
echo "renderer RSS       : $(mb $R_RSS) MB"
echo "other Vivaldi RSS  : $(mb $O_RSS) MB  ($O_N processes)"
echo "total Vivaldi RSS  : $(mb $((R_RSS + O_RSS))) MB"

PREV="$DIR/vivaldi-snapshot-before.txt"
if [[ "$LABEL" == "after" && -f "$PREV" ]]; then
  read P_R_N P_R_RSS P_O_N P_O_RSS <<< "$(summarize "$PREV")"
  echo
  echo "=== before -> after ==="
  printf "renderer processes : %d -> %d  (%+d)\n" "$P_R_N" "$R_N" "$((R_N - P_R_N))"
  printf "renderer RSS       : %s -> %s MB  (%s MB)\n" \
    "$(mb $P_R_RSS)" "$(mb $R_RSS)" "$(echo "scale=1; ($R_RSS - $P_R_RSS)/1024" | bc)"
  printf "total Vivaldi RSS  : %s -> %s MB  (%s MB)\n" \
    "$(mb $((P_R_RSS + P_O_RSS)))" "$(mb $((R_RSS + O_RSS)))" \
    "$(echo "scale=1; (($R_RSS + $O_RSS) - ($P_R_RSS + $P_O_RSS))/1024" | bc)"
  echo
  echo "PIDs that went away:"
  comm -23 <(awk '{print $2}' "$PREV" | sort) <(awk '{print $2}' "$SNAP" | sort) \
    | while read p; do grep -m1 " $p " "$PREV" | awk '{printf "  pid %s  %.0f MB (%s)\n", $2, $3/1024, $1}'; done
  echo "PIDs that appeared:"
  comm -13 <(awk '{print $2}' "$PREV" | sort) <(awk '{print $2}' "$SNAP" | sort) \
    | while read p; do grep -m1 " $p " "$SNAP" | awk '{printf "  pid %s  %.0f MB (%s)\n", $2, $3/1024, $1}'; done
fi
