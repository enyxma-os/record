# Enyxma Record

> **Dil:** [English](./README.md) | **Türkçe**

Wayland için sıfır kopya GPU ekran kaydedici servisi, CLI, Stüdyo arayüzü ve PipeWire RNNoise modülü.

## Kurulum

### NixOS Flake

Tüm ikilileri, `gpu-screen-recorder` aracını, PipeWire `rnnoise_source` filtresini, systemd kullanıcı servislerini ve üst çubuk eklentisini Home Manager gerektirmeden kurar:

```nix
inputs.enyxma-record.url = "git+https://codeberg.org/enyxma/record";
```

```nix
imports = [ inputs.enyxma-record.nixosModules.default ];
enyxma.record.enable = true;
```

Home Manager modülü:

```nix
imports = [ inputs.enyxma-record.homeManagerModules.default ];
enyxma.record.enable = true;
```

### Derlemeden Çalıştırma

Nix kurulu herhangi bir Linux dağıtımında Rust derlemeden doğrudan çalıştırılabilir:

```bash
nix run git+https://codeberg.org/enyxma/record -- status
```

Hazır derlenmiş ikililer [Releases](https://codeberg.org/enyxma/record/releases) sayfasında yayınlanacaktır.

### Kaynaktan Derleme

Yalnızca Rust ile yerel derleme yapmak isteyen geliştiriciler için:

```bash
git clone https://codeberg.org/enyxma/record && \
  cd record && \
  ./scripts/doctor.sh && \
  cargo install --path .
```

## Günlük Kullanım

```bash
# Stüdyo panelini aç veya kapat
enyxma-record panel toggle

# 60 FPS tam ekran kaydını başlat veya durdur
enyxma-record toggle --fps 60

# Seçili bölgeyi mikrofonla kaydet
enyxma-record start --target region --mic

# 60 saniyelik anlık tekrar tamponu başlat ve klibi kaydet
enyxma-record replay start --buffer-seconds 60
enyxma-record replay save

# Servis durumunu ve son kayıtları gör
enyxma-record status
enyxma-record history --limit 10
```

Tüm alt komutlar ve bayraklar için `enyxma-record --help` çalıştırın.

## Bileşenler

- `enyxma-recordd` — `gpu-screen-recorder` süreçlerini, anlık tekrar tamponunu ve geçmişi `$XDG_RUNTIME_DIR/enyxma-record/control.sock` üzerinden yöneten Rust servisi.
- `enyxma-record` — Gerektiğinde servisi başlatan, `slurp` bölge seçimi ve `watch` canlı akışı sunan CLI istemcisi.
- `enyxma-record-studio` — Canlı sayaç, Duraklat/Devam/İptal, Anlık Tekrar ve Geçmiş sekmelerini içeren Quickshell paneli.
- `bar-plugin` — Enyxma Shell üst çubuk kayıt kapsülü.
- `enyxma-record-hook` — Kayıt diske yazıldığında `gpu-screen-recorder` tarafından çağrılan geri bildirim aracı.

## Bağımlılıklar

| Araç / Aygıt | Düzey | Eksikse ne olur |
| :--- | :--- | :--- |
| `gpu-screen-recorder` | Zorunlu | Kayıt başlatılamaz |
| `slurp` | Zorunlu | `--target region` çalışmaz |
| `wl-copy` | Zorunlu | `--copy-path` ve `copy` çalışmaz |
| `flock` | Zorunlu | Tekil Stüdyo kilidi çalışmaz |
| `/dev/dri/renderD*` | Önerilen | GPU donanım kodlaması kullanılamaz |
| `quickshell` | İsteğe bağlı | `enyxma-record panel` açılmaz; CLI kayıt çalışır |
| `notify-send`, `xdg-open` | İsteğe bağlı | Bildirimler ve `open-dir` çalışmaz |
| `pactl` veya `pw-cli` | İsteğe bağlı | `devices` ses kaynaklarını listeleyemez |

## Lisans

GPL-3.0-or-later — [LICENSE](./LICENSE)
