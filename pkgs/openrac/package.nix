# OpenRAC: native PC ports of the PS2 Ratchet & Clank games, decompiled to C.
#
# What's packaged is the OpenRAC Launcher (Tauri/WebKitGTK). The AppImage
# carries the prebuilt game binaries (port/build/release/openrac-rac1-*,
# openrac-rac2-*) and a bundled python-build-standalone that runs the asset
# extractor against your disc image. Those are generic-Linux binaries
# (glibc-linked, SDL3 static with dlopen'd X11/Wayland/GL/Vulkan/audio), so
# they only work as children of this FHS wrapper: start the games from the
# launcher. Up Your Arsenal ships as Windows .exe only in 1.2.0.
#
# The launcher's own self-updater can't replace a store path; bump the
# version here instead.
{
  lib,
  appimageTools,
  fetchurl,
}:

let
  pname = "openrac";
  version = "1.2.0";

  src = fetchurl {
    url = "https://github.com/OpenRAC/OpenRAC/releases/download/launcher-v${version}/OpenRAC.Launcher_${version}_amd64.AppImage";
    hash = "sha256-o9VLyBcNARt2TYOmvcwfHBpVheJyPPS66mRBX+d4sfU=";
  };

  appimageContents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraPkgs =
    pkgs: with pkgs; [
      # the games (SDL3, dlopen'd): Vulkan/GL, audio, Wayland, input
      vulkan-loader
      libGL
      libdrm
      libgbm
      pipewire
      libpulseaudio
      alsa-lib
      libdecor
      libxkbcommon
      wayland
      xorg.libXtst
      xorg.libXScrnSaver
    ];

  # The bundled Python's OpenSSL looks for /etc/ssl/cert.pem or hashed
  # /etc/ssl/certs/*.0, neither of which NixOS has.
  # WebKitGTK's DMA-BUF renderer draws a blank window on NVIDIA; only the
  # launcher UI uses WebKit, so turning it off costs nothing.
  profile = ''
    export SSL_CERT_FILE="''${SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}"
    export WEBKIT_DISABLE_DMABUF_RENDERER="''${WEBKIT_DISABLE_DMABUF_RENDERER:-1}"
  '';

  extraInstallCommands = ''
    install -Dm444 "${appimageContents}/OpenRAC Launcher.desktop" \
      $out/share/applications/openrac.desktop
    substituteInPlace $out/share/applications/openrac.desktop \
      --replace-fail 'Exec=openrac-launcher' 'Exec=openrac %u'
    mkdir -p $out/share/icons
    cp -r ${appimageContents}/usr/share/icons/hicolor $out/share/icons/
  '';

  meta = {
    description = "Launcher for OpenRAC, native PC ports of the PS2 Ratchet & Clank games, played from your own disc";
    homepage = "https://openrac.dev/";
    downloadPage = "https://github.com/OpenRAC/OpenRAC/releases";
    changelog = "https://github.com/OpenRAC/OpenRAC/releases/tag/launcher-v${version}";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "openrac";
  };
}
