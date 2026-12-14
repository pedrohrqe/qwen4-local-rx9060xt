#!/usr/bin/env bash
# Mostra o perfil em uso, a memória e os últimos pedidos.
echo "Contêineres:"; docker ps --filter name=qwen4 --format '  {{.Names}}  {{.Status}}'
p=$(docker inspect -f '{{index .Config.Labels "qwen4.profile"}}' qwen4-radiance 2>/dev/null) && echo "Perfil: $p" || echo "O Radiance está desligado."
echo "VRAM usada: $(( $(cat /sys/class/drm/card*/device/mem_info_vram_used 2>/dev/null | sort -n | tail -1) / 1048576 )) MiB"
echo "RAM disponível: $(awk '/MemAvailable/ {printf "%.1f GB", $2/1048576}' /proc/meminfo)"
echo "Governor da CPU: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor)"
echo "Últimos pedidos:"; docker logs qwen4-radiance 2>&1 | grep ' done from ' | tail -3 | sed 's/^/  /'
