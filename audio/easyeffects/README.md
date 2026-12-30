# Presets de áudio do TUF Control (Easy Effects)

Estes arquivos são os presets, respostas de impulso (`.irs`) e autoloads usados
pela aba **Áudio** do TUF Control no Easy Effects 8.x:

- `output/`: `Dolby-Balanced`, `Dolby-Detailed`, `Dolby-Warm` e `Nothing`;
- `input/`: `Mic-Noise-Cancellation` (DeepFilterNet), `Mic-RNNoise` e `Nothing`;
- `irs/`: respostas de impulso dos presets de alto-falantes;
- `autoload/`: associação dos presets aos dispositivos de áudio do FX507VV
  (alto-falantes e microfone internos).

O script `bin/asustuf-install-audio` instala o Easy Effects pelo Flathub (se
faltar), copia estes arquivos para
`~/.var/app/com.github.wwmm.easyeffects/data/easyeffects/` (fazendo backup dos
arquivos diferentes já existentes em `~/.config/asustuf/backups/`) e inicia o
serviço do Easy Effects. Ele é chamado pelo instalador do Flatpak/TUF Control
e também pode ser executado manualmente (sem `sudo`).
