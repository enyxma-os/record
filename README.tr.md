# Enyxma Record (`v0.2.0`)

> **Dil / Language:** [English](./README.md) | **Türkçe**

**Enyxma OS** ve **Hyprland / Wayland** için sıfır kopya GPU ekran kaydedici servisi, komut satırı aracı ve PipeWire `RNNoise` ses gürültü engelleme modülü; bağımsız Nix Flake olarak paketlenmiştir.

- **Depo:** https://codeberg.org/enyxma/record
- **Lisans:** GPL-3.0-or-later — [LICENSE](./LICENSE)

## Mimari

- `enyxma-recordd`: `gpu-screen-recorder` alt süreçlerinin gerçek PID değerlerini tutan, durum makinesini — `idle`, `recording`, `paused`, `saving` —, anlık tekrar tamponunu ve kayıt geçmişini `$XDG_RUNTIME_DIR/enyxma-record/control.sock` (`0600`) NDJSON UNIX soketi üzerinden yöneten Rust kullanıcı servisi.
- `enyxma-record`: Gerektiğinde servisi otomatik başlatan, `slurp` ile bölge seçebilen, `panel` ile Stüdyo arayüzünü açan ve `watch` ile canlı durum akışı sunan CLI istemcisi.
- `enyxma-record-studio`: Çift temalı Quickshell Stüdyo paneli; canlı sayaç, Duraklat/Devam/İptal, Anlık Tekrar Tamponu ve Geçmiş sekmelerini sunar.
- `bar-plugin`: Enyxma Shell üst çubuğuna yerleşen canlı kayıt kapsülü.
- `enyxma-record-hook`: `gpu-screen-recorder -sc` tarafından kayıt veya anlık tekrar diske yazıldığında çağrılan geri bildirim ikilisi.
- **PipeWire RNNoise Zinciri:** Boşta `%0` işlemci tüketen `node.passive = true` ayarlı `rnnoise_source` sanal mikrofonu.

## Kurulum Rehberi

Enyxma Record bağımsız bir **Lego parçasıdır**: yalnızca `$XDG_RUNTIME_DIR/enyxma-record/` ve bağlandığında `~/.config/enyxma/plugins/record` yollarını kullanır; herhangi bir Wayland ortamında veya Enyxma Shell ile çakışmadan çalışır.

### Seçenek A: NixOS Flake (Önerilen — Eksik Bağımlılık Yok)

```nix
inputs = {
  enyxma-record.url = "git+https://codeberg.org/enyxma/record";
};
```

#### NixOS Sistem Modülü (Home Manager Gerektirmez)

```nix
imports = [
  inputs.enyxma-record.nixosModules.default
];

enyxma.record.enable = true;
```

CLI ikilisini kurar, `gpu-screen-recorder` ve PipeWire `rnnoise_source` (`noiseSuppression.enable`) zincirini açar; ayrıca Home Manager gerektirmeden `enyxma-recordd` ve `enyxma-record-studio` kullanıcı servislerini ve üst çubuk eklentisini (`/etc/xdg/enyxma/plugins/record`) otomatik bağlar.

#### Home Manager Modülü

```nix
imports = [
  inputs.enyxma-record.homeManagerModules.default
];

enyxma.record.enable = true;
```

### Seçenek B: Bağımsız Kurulum / Diğer Linux Dağıtımları

Herhangi bir Linux dağıtımında dağıtıma özel kurulum betiği olmadan Rust (`cargo`) ile doğrudan derlemek için:

```bash
# 1. Depoyu klonlayın
git clone https://codeberg.org/enyxma/record
cd record

# 2. Zorunlu/isteğe bağlı araçları ve GPU kodlama düğümünü denetleyin (salt-okunur)
./scripts/doctor.sh

# 3. İkilileri derleyip ~/.cargo/bin dizinine kurun
cargo install --path .
```

## Bağımlılıklar

| Araç / Düğüm | Düzey | Görev ve Eksiklik Durumu |
| :--- | :--- | :--- |
| `gpu-screen-recorder` | **Zorunlu** | Sıfır kopya GPU ekran yakalama arka ucu |
| `slurp` | **Zorunlu** | Wayland bölge seçici (`--target region`) |
| `wl-copy` | **Zorunlu** | Kayıt dosya yolunu panoya kopyalama (`wl-clipboard`) |
| `flock` | **Zorunlu** | Tekil Stüdyo örneği kilidi (`util-linux`) |
| `/dev/dri/renderD*` | **Önerilen** | VA-API / NVENC donanım kodlaması için DRM düğümü |
| `quickshell` | İsteğe Bağlı | Stüdyo arayüz paneli (`enyxma-record-studio`) |
| `notify-send`, `xdg-open` | İsteğe Bağlı | Masaüstü bildirimleri ve kayıt klasörünü açma |
| `pactl` veya `pw-cli` | İsteğe Bağlı | PipeWire ses / RNNoise aygıt listeleme |

## Komut Satırı Kullanımı

```bash
enyxma-record status [--json]
enyxma-record start [--target screen|portal|region] [--output AD] [--region WxH+X+Y] [--fps 30|60|120] [--codec h264|hevc|av1] [--quality medium|high|very_high|ultra] [--mic] [--no-desktop-audio] [--no-denoise] [--no-cursor] [--quiet-start] [--copy-path] [--file YOL]
enyxma-record stop
enyxma-record toggle [--target screen|portal|region] [--fps 30|60|120] [--mic]
enyxma-record pause
enyxma-record discard
enyxma-record panel [toggle|open|close]
enyxma-record replay start [--output AD] [--fps 30|60|120] [--buffer-seconds 60] [--no-desktop-audio] [--mic] [--no-denoise]
enyxma-record replay save
enyxma-record replay stop
enyxma-record devices [--json]
enyxma-record history [--limit 20] [--json]
enyxma-record delete <yol>
enyxma-record copy <yol>
enyxma-record open-dir
enyxma-record clear-error
enyxma-record osd <rozet> <metin>
enyxma-record watch
```

