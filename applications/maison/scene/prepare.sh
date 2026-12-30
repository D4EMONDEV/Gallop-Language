#!/bin/sh
# Prépare tous les shaders du paquet, après un changement. Il faut glslc : le paquet du même nom sur Ubuntu et Debian, ou le SDK de Vulkan.
cd "$(dirname "$0")" || exit 1
for f in shaders/*.vert shaders/*.frag shaders/*.comp village/*.frag village/*.comp tests/*.frag tests/*.vert tests/*.comp simulations/*.comp; do
    glslc -O --target-env=vulkan1.3 -I . "$f" -o "$f.spv" || exit 1
done
