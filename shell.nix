with import <nixpkgs> { };

mkShell {
  nativeBuildInputs = [
    pkg-config
    pulseaudio
  ];

  LD_LIBRARY_PATH = lib.makeLibraryPath [
    pulseaudio.dev
  ];
}
