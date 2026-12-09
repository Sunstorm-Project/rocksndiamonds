PKG_CODE="SSTrndia"
VERSION="4.4.1.3"
URL="https://www.artsoft.org/RELEASES/linux/rocksndiamonds/rocksndiamonds-4.4.1.3-linux.tar.gz"
SHA256="11bc23846bbd6db3172e4f08e92880a758ca63f082a33553ad8c38f4eb2f9077"

build_rocksndiamonds() {
    banner "Building: rocksndiamonds ${VERSION}"
    local staging_destination="${STAGING}/rocksndiamonds"
    local source_directory="${WORK}/rocksndiamonds-${VERSION}"
    rm -rf "$staging_destination" "${source_directory}"

    ensure_deps rocksndiamonds

    download "${URL}" "${SOURCES}/rocksndiamonds-${VERSION}-linux.tar.gz"
    verify_sha256 "${SOURCES}/rocksndiamonds-${VERSION}-linux.tar.gz" "${SHA256}"
    cd "$WORK" && tar xf "${SOURCES}/rocksndiamonds-${VERSION}-linux.tar.gz"

    cd "${source_directory}"

    # Rocks'n'Diamonds uses a plain Makefile, not autoconf.
    # The Makefile runs 'sdl2-config' to detect SDL2 — make it accessible
    # by symlinking the cross-compiled sdl2-config into PATH.
    ln -sf "${SYSROOT}${PREFIX}/bin/sdl2-config" /usr/local/bin/sdl2-config

    local sdl2_cflags
    local sdl2_libs
    sdl2_cflags="$("${SYSROOT}${PREFIX}/bin/sdl2-config" --cflags 2>/dev/null || echo "-I${SYSROOT}${PREFIX}/include/SDL2")"
    sdl2_libs="$("${SYSROOT}${PREFIX}/bin/sdl2-config" --libs 2>/dev/null || echo "-lSDL2")"

    local rocksndiamonds_cflags="${COMMON_CFLAGS} ${COMMON_CPPFLAGS} ${sdl2_cflags}"
    local rocksndiamonds_ldflags="${COMMON_LDFLAGS} ${sdl2_libs} -lSDL2_image -lSDL2_mixer -lSDL2_net ${COMMON_LIBS} -lm -lz"

    # Remove any pre-built Linux binary from the source tarball so we
    # don't accidentally package x86_64 instead of our cross-compiled SPARC.
    rm -f rocksndiamonds src/rocksndiamonds 2>/dev/null || true

    # Patch: GCC 15 requires explicit #include <limits.h> for INT_MAX
    if ! grep -q '<limits.h>' src/libgame/misc.c 2>/dev/null; then
        sed -i '1i #include <limits.h>' src/libgame/misc.c
        log "  Patched misc.c: added #include <limits.h>"
    fi

    log "  Building rocksndiamonds..."
    logged_make "${LOGS}/rocksndiamonds-make.log" -j"${NPROC}" \
        TARGET=sdl2 \
        CC="${CC}" \
        CFLAGS="${rocksndiamonds_cflags}" \
        LDFLAGS="${rocksndiamonds_ldflags}"

    # Manual install — no make install target for cross-compilation
    log "  Installing rocksndiamonds to staging..."
    mkdir -p "${staging_destination}${PREFIX}/bin" || return 1

    # Prefer src/ (where make puts the freshly built binary)
    if [ -f src/rocksndiamonds ]; then
        cp src/rocksndiamonds "${staging_destination}${PREFIX}/bin/"
    elif [ -f rocksndiamonds ]; then
        cp rocksndiamonds "${staging_destination}${PREFIX}/bin/"
    else
        log "  WARNING: rocksndiamonds binary not found after build"
        return 1
    fi

    # Verify it's actually SPARC
    file_type=$(file "${staging_destination}${PREFIX}/bin/rocksndiamonds" 2>&1)
    if echo "${file_type}" | grep -q "SPARC"; then
        log "  Binary: ${file_type}"
    else
        log "  ERROR: binary is not SPARC — got: ${file_type}"
        return 1
    fi

    # Keep the engine separate from the upstream artwork, music, and levels.
    local documentation_dir="${staging_destination}${PREFIX}/share/doc/rocksndiamonds"
    mkdir -p "${documentation_dir}" || return 1
    cp COPYING CREDITS "${documentation_dir}/" || return 1
    cp src/game_bd/COPYING "${documentation_dir}/COPYING.game_bd" || return 1
    cp "${PACKAGES_DIR}/rocksndiamonds/README.Solaris" "${documentation_dir}/" || return 1

    pkg_staging "${PKG_CODE}" "${VERSION}" "${staging_destination}" "${PACKAGES_DIR}/rocksndiamonds"
}
