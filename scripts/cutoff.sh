#!/usr/bin/env bash
# What ended a run for want of room or network, which says nothing about the proofs.
cut_off() {
  local free
  free=$(df -Pk "$HOME" | awk 'NR == 2 { print $4 }')
  if [ "${free:-0}" -lt $((1024 * 1024)) ] || grep -qE 'No space left on device|Disk quota exceeded' "$1"; then
    echo disk
  elif grep -qE 'OutOfMemoryError|Cannot allocate memory|Server terminated abruptly|\((Killed|Exit 137)\)' "$1"; then
    echo memory
  elif grep -qE 'Error downloading|UnknownHostException|Unknown host|Could not resolve host|Temporary failure in name resolution|Network is unreachable|Connection (reset|refused|timed out)|(connect|Read) timed out|GET returned 5[0-9][0-9]' "$1"; then
    echo network
  fi
}

reason() {
  case $1 in
    disk) echo "the runner ran out of disk space" ;;
    memory) echo "the runner ran out of memory" ;;
    network) echo "a download failed" ;;
  esac
}
