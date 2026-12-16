# Don't forget to update the README and other docs when you change these!
# 23.0 is the first Docker Engine release that pulls zstd-compressed layers.
MIN_DOCKER_VERSION='23.0.0'
MIN_COMPOSE_VERSION='2.32.2'

MIN_PODMAN_VERSION='4.9.3'
MIN_PODMAN_COMPOSE_VERSION='1.3.0'

MIN_BASH_VERSION='4.4.0'

# 16 GB minimum host RAM, but there'll be some overhead outside of what
# can be allotted to docker
if [[ "$COMPOSE_PROFILES" == "errors-only" ]]; then
  MIN_RAM_HARD=7000 # MB
  MIN_CPU_HARD=2
else
  MIN_RAM_HARD=14000 # MB
  MIN_CPU_HARD=4
fi
