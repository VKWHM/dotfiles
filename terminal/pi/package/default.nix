{
  buildNpmPackage,
  nodejs_24,
  makeWrapper,
  lib,
}:
buildNpmPackage {
  pname = "pi-coding-agent";
  version = "1.7.0";
  src = ./.;
  nodejs = nodejs_24;
  npmDepsHash = "sha256-0QilGb9arR5ds1OpFk7NCDf8Kb6bdJF0FdFmjxV1cvg=";
  dontNpmBuild = true;
  dontNpmInstall = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib" "$out/bin"
    cp -r node_modules "$out/lib/"
    makeWrapper ${nodejs_24}/bin/node "$out/bin/pi" \
      --add-flags "$out/lib/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js" \
      --prefix PATH : "${lib.makeBinPath [nodejs_24]}"
    runHook postInstall
  '';
  nativeBuildInputs = [makeWrapper];
  meta.mainProgram = "pi";
}
