# Sustain (https://github.com/open-sustain/sustain): music library and player
# for Linux (Rust + GTK4 + GStreamer).
#
# Upstream has no Nix packaging and only ships a Debian package and a Flatpak
# bundle, so we build from source. Version bumps happen here: update `version`
# and the `src` hash. The build steps (translations, desktop entry, AppStream
# metadata, icons) mirror upstream's .deb and Flatpak manifests.
final: prev:
let
  version = "0.11.0-beta.17";
in
{
  sustain = final.rustPlatform.buildRustPackage (finalAttrs: {
    pname = "sustain";
    inherit version;

    src = final.fetchFromGitHub {
      owner = "open-sustain";
      repo = "sustain";
      tag = "v${version}";
      hash = "sha256-7qkAO6Brya6qY0lFCFemlCB3SmWBsN/y/vuBmBrP+70=";
    };

    cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";

    nativeBuildInputs = with final; [
      pkg-config
      wrapGAppsHook4
      gettext # msgfmt, called by `cargo xtask i18n-compile` in postInstall
    ];

    buildInputs =
      with final;
      [
        gtk4
        librsvg # renders the SVG app and symbolic icons through GdkPixbuf
        libdiscid # audio-CD ripping (the default `optical` feature)
        llvmPackages.libclang # discid-sys runs bindgen, which dlopens libclang
        # Nixpkgs' cargo setup hook forces libsqlite3-sys onto pkg-config's
        # system library (LIBSQLITE3_SYS_USE_PKG_CONFIG), overriding rusqlite's
        # `bundled` feature.
        sqlite
      ]
      ++ (with final.gst_all_1; [
        gstreamer
        gst-plugins-base
        gst-plugins-good
        gst-plugins-bad
        gst-plugins-ugly
        gst-libav
      ]);

    env = {
      LIBCLANG_PATH = "${final.lib.getLib final.llvmPackages.libclang}/lib";
      # The binary resolves its gettext catalogs at this compile-time path.
      SUSTAIN_INSTALLED_LOCALE_DIR = "${placeholder "out"}/share/locale";
    };

    cargoBuildFlags = [
      "-p"
      "sustain-app"
    ];

    doCheck = false; # workspace tests need a display and audio stack

    postInstall = ''
      cargo run --offline --locked -p xtask -- i18n-compile

      install -Dm644 target/i18n/dist/io.github.open_sustain.sustain.desktop \
        $out/share/applications/io.github.open_sustain.sustain.desktop
      install -Dm644 target/i18n/dist/io.github.open_sustain.sustain.metainfo.xml \
        $out/share/metainfo/io.github.open_sustain.sustain.metainfo.xml

      for catalog in target/i18n/dist/locale/*/LC_MESSAGES/sustain.mo; do
        install -Dm644 "$catalog" "$out/share/locale/''${catalog#target/i18n/dist/locale/}"
      done

      install -Dm644 data/icons/hicolor/scalable/apps/io.github.open_sustain.sustain.svg \
        $out/share/icons/hicolor/scalable/apps/io.github.open_sustain.sustain.svg
      install -Dm644 -t $out/share/icons/hicolor/scalable/actions \
        data/icons/hicolor/scalable/actions/sustain-*-symbolic.svg
    '';

    meta = {
      description = "Music library and player for Linux, inspired by 2010s iTunes";
      homepage = "https://github.com/open-sustain/sustain";
      license = final.lib.licenses.gpl3Plus;
      mainProgram = "sustain";
      platforms = final.lib.platforms.linux;
    };
  });
}
