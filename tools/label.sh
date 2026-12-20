#!/usr/bin/env bash
case "${LB_LABEL:-host}" in
  host) hostname ;;
  cpu) sed -n 's/^model name\t: //p' /proc/cpuinfo | head -1 | tr 'A-Z' 'a-z' | sed -E 's/\((r|tm)\)//g; s/^(amd|intel) //; s/ w\/ .*//; s/ [0-9]+-core processor//; s/ processor//; s/ cpu @.*//; s/[^a-z0-9]+/-/g; s/^-|-$//g' | grep . || { echo "no CPU model in /proc/cpuinfo; use LB_LABEL=host" >&2; exit 2; } ;;
  *) echo "LB_LABEL must be host or cpu" >&2; exit 2 ;;
esac
