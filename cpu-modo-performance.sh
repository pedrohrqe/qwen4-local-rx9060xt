#!/usr/bin/env bash
# Põe a CPU em modo performance (o Radiance fica mais rápido). Pede a senha.
# A mudança se perde ao reiniciar o PC.
pkexec sh -c 'for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > "$f"; done'
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
