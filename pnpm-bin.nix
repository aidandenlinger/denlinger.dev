{
  stdenv,
  stdenvNoCC,
  fetchurl,
  lib,
  autoPatchelfHook,
  installShellFiles,
  makeWrapper,
  versionCheckHook,

  version,
  hashes,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "pnpm_12_bin";
  inherit version;

  src =
    let
      system = stdenvNoCC.hostPlatform.system;
      platformString =
        {
          "aarch64-darwin" = "darwin-arm64";
          "x86_64-linux" = "linux-x64";
        }
        .${system} or (throw "pnpm_12_bin does not support system ${system}");
    in
    fetchurl {
      url = "https://github.com/pnpm/pnpm/releases/download/v${finalAttrs.version}/pnpm-${platformString}.tar.gz";
      hash = hashes.${system} or (throw "pnpm_12_bin does not have a hash for system ${system}");
    };

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isLinux [
    autoPatchelfHook
    (lib.getLib stdenv.cc.cc)
  ];

  # Already stripped
  dontStrip = true;

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall

    install -m755 -D pnpm "$out"/lib/pnpm/pnpm
    cp -R dist "$out"/lib/pnpm/dist

    mkdir -p "$out"/bin
    ln -s "$out"/lib/pnpm/pnpm "$out"/bin/pnpm

    runHook postInstall
  '';

  postInstall = ''
    makeWrapper "$out"/bin/pnpm "$out"/bin/pnpx \
      --add-flag "dlx"

    ln -s "$out"/bin/pnpm "$out"/bin/pn
    ln -s "$out"/bin/pnpx "$out"/bin/pnx
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  meta.mainProgram = "pnpm";
})
