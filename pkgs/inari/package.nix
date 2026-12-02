# Inari: a PipeWire mixer (a fork of NC1107/sink) whose Headset tab talks to
# the SteelSeries Arctis Nova Pro Wireless base station over /dev/hidraw. It
# can edit the base station's own 10-band EQ and presets, which are stored on
# the device, so the app only needs to run while you change settings.
#
# Built from source rather than from the release AppImage: it's a Tauri
# (WebKitGTK) app, and the AppImage's bundled WebKit/GTK misbehave on NixOS.
# The release .deb's udev rule (hidraw uaccess for vendor 1038) is installed
# into $out/lib/udev/rules.d, so add this package to `services.udev.packages`.
#
# The in-app updater only *installs* on Debian (pkexec apt-get). Here it just
# shows an "update available" notice, so bump version + hashes by hand.
{
  lib,
  rustPlatform,
  fetchFromGitHub,
  fetchNpmDeps,
  cargo-tauri,
  nodejs,
  npmHooks,
  pkg-config,
  wrapGAppsHook3,
  glib-networking,
  gtk3,
  libayatana-appindicator,
  libsoup_3,
  openssl,
  pipewire,
  webkitgtk_4_1,
  # runtime tools it shells out to
  curl,
  ffmpeg,
  pulseaudio,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "inari";
  version = "1.0.14";

  src = fetchFromGitHub {
    owner = "fbnlrz";
    repo = "Inari";
    tag = "v${finalAttrs.version}";
    hash = "sha256-7FhG35Swjkd3dairK7hAL0K2e+oSRu+QUcp0Gnd7tmc=";
  };

  cargoHash = "sha256-8OaebDJat5ZhpPRusS5kM8ENKb4G7Qx1ZsZ+J+XTtuo=";

  npmDeps = fetchNpmDeps {
    name = "${finalAttrs.pname}-${finalAttrs.version}-npm-deps";
    inherit (finalAttrs) src;
    hash = "sha256-DkaYxHgKwIxfDI3NT139gPMtQPXm05vzMDPtmvTHZ6g=";
  };

  # Two upstream UI bugs, fixed here.
  #
  # The window is frameless + transparent (only so its rounded corners show
  # through). On COSMIC + NVIDIA, WebKitGTK then leaves whole tiles of the
  # window see-through, so ship an opaque window: square corners, no glitch.
  postPatch = ''
    substituteInPlace src-tauri/tauri.conf.json \
      --replace-fail '"transparent": true' '"transparent": false'

    # The EQ faders (.hs-eq-fader, 6x100 px, vertical via writing-mode) lose
    # their size to the generic `input[type="range"] { width: 100%; height: 4px }`
    # rule, which has higher specificity. That leaves a 4 px tall track, so any
    # drag lands on -10 dB and the thumb never moves. Restore the size with a
    # more specific selector.
    cat >> src/styles/globals.css <<'EOF'
    input[type="range"].hs-eq-fader {
      width: 6px;
      height: 100px;
    }
    EOF
  '';

  # Cargo.lock is at the workspace root; the Tauri crate is src-tauri.
  buildAndTestSubdir = "src-tauri";

  nativeBuildInputs = [
    cargo-tauri.hook
    nodejs
    npmHooks.npmConfigHook
    pkg-config
    rustPlatform.bindgenHook # pipewire-rs generates libspa bindings
    wrapGAppsHook3
  ];

  buildInputs = [
    glib-networking
    gtk3
    libayatana-appindicator
    libsoup_3
    openssl
    pipewire
    webkitgtk_4_1
  ];

  # The test suite needs a live PipeWire session and /dev/hidraw.
  doCheck = false;

  preFixup = ''
    gappsWrapperArgs+=(
      # The tray library is dlopen'd, and Inari aborts at startup without it.
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libayatana-appindicator ]}
      # pactl for the mixer, curl for the update check, ffmpeg for OLED video.
      --prefix PATH : ${
        lib.makeBinPath [
          curl
          ffmpeg
          pulseaudio
        ]
      }
    )
  '';

  meta = {
    description = "PipeWire mixer with SteelSeries Arctis Nova Pro Wireless base-station control";
    homepage = "https://github.com/fbnlrz/Inari";
    changelog = "https://github.com/fbnlrz/Inari/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.gpl3Only;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "inari";
  };
})
