{
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_24,
}:
buildNpmPackage {
  pname = "rex-scry";
  version = "0.1.0";
  src = fetchFromGitHub {
    owner = "AlbertoBarrago";
    repo = "rex-scry";
    rev = "628c9fbd5ccdd02c0feeddeba4617de37c317acb";
    hash = "sha256-iiSYiogLnSnw0vYM6iKtRSIITD0UrSZ7M58ikTpUl9w=";
  };
  nodejs = nodejs_24;
  npmDepsHash = "sha256-Cdmy/m5pg4P9GB4IkmxrwDR2AJKGh5QbtC7PvDvrGNs=";
  postInstall = ''
    mkdir -p "$out/share/rex" "$out/share/nvim"
    cp -r nvim/. "$out/share/nvim/"
    awk '
      BEGIN { RS = ""; ORS = "\n\n" }
      /local function focused_dir\(\)/ {
        print "local function focused_dir(ctx)\n  return require(\"whm.context\").checkout(ctx)\nend"
        next
      }
      !/^-- Change or remove these lines/ && !/name[[:space:]]*=[[:space:]]*"rex_scry_copy"/
    ' rex/rex-scry.lua > "$out/share/rex/rex-scry.lua"
    substituteInPlace "$out/share/rex/rex-scry.lua" \
      --replace-fail 'local REX_SCRY_BIN = "rex-scry"' "local REX_SCRY_BIN = \"$out/bin/rex-scry\"" \
      --replace-fail 'local dir = focused_dir()' 'local dir = focused_dir(ctx)'
  '';
  meta.mainProgram = "rex-scry";
}
