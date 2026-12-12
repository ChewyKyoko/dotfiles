{
  lib,
  rustPlatform,
  pkg-config,
  installShellFiles,
  scdoc,
  python3,
  cairo,
  pango,
  pam,
  libGL,
  libxkbcommon,
  wayland,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage {
  pname = "swaywardlock";
  version = "26.10.0-beta.3";

  src = fetchFromGitHub {
    owner = "swayward-wm";
    repo = "swaywardlock";
    rev = "ddfe81f138f81d8933c614d62fd4673ab0d79798";
    hash = "sha256-ypLCL7sCRVGr3eccMzNoKnQXTn5lJZRPQAXdRgr+X0A=";
  };

  postPatch = ''
    patchShebangs contrib/swaylock-to-kdl contrib/hyprlock-to-kdl
  '';

  cargoLock = {
    allowBuiltinFetchGit = true;
    lockFile = ./swaywardlock-cargo.lock;
  };
  strictDeps = true;
  nativeBuildInputs = [
    pkg-config
    installShellFiles
    scdoc
    python3
  ];

  buildInputs = [
    cairo
    pango
    pam
    libGL
    libxkbcommon
    wayland
    python3
  ];

  buildNoDefaultFeatures = true;
  buildFeatures = [ ];
  doCheck = false;

  postInstall = ''
    installShellCompletion --cmd swaywardlock \
      --bash <($out/bin/swaywardlock completions bash) \
      --fish <($out/bin/swaywardlock completions fish) \
      --zsh <($out/bin/swaywardlock completions zsh)
    scdoc < docs/swaywardlock.1.scd > swaywardlock.1
    installManPage swaywardlock.1
    install -Dm755 contrib/swaylock-to-kdl $out/bin/swaywardlock-swaylock-to-kdl
    install -Dm755 contrib/hyprlock-to-kdl $out/bin/swaywardlock-hyprlock-to-kdl
    mkdir -p $out/share/doc/swaywardlock
    cp -r docs examples pam $out/share/doc/swaywardlock/
    install -m644 README.md LICENSE $out/share/doc/swaywardlock/
    python3 contrib/check-doc-kdl $out/bin/swaywardlock
    for example in examples/*.kdl; do
      $out/bin/swaywardlock validate -c "$example"
    done
  '';

  env.RUSTFLAGS = toString (
    map (arg: "-C link-arg=" + arg) [
      "-Wl,--push-state,--no-as-needed"
      "-lEGL"
      "-lwayland-client"
      "-lwayland-egl"
      "-Wl,--pop-state"
    ]
  );

  meta = {
    description = "Wayland screen locker for the swayward-wm family";
    homepage = "https://github.com/swayward-wm/swaywardlock";
    license = lib.licenses.gpl3Plus;
    mainProgram = "swaywardlock";
    platforms = lib.platforms.linux;
  };
}
