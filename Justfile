set shell := ["bash", "-uc"]

default: verify

verify: check-leaks check-shell fmt-check qml-lint
	@echo "✅ Enyxma Record statik doğrulamaları geçti."

check-leaks:
	@echo "🔍 Sabit yol ve sızıntı denetimi yapılıyor..."
	@! grep -rnE '/home/|/run/user/[0-9]+' src nix ui 2>/dev/null || (echo "❌ HATA: Kod içinde sabit kullanıcı yolu tespit edildi!" && exit 1)
	@echo "✅ Sabit yol sızıntısı yok."

check-shell:
	@echo "🔍 Kabuk çağrısı (sh -c / bash -c) denetimi..."
	@! grep -rnE 'Command::new\("(ba)?sh"\)|\[\s*"(ba)?sh"\s*,\s*"-c"' src ui 2>/dev/null || (echo "❌ HATA: sh -c / bash -c bulundu!" && exit 1)
	@echo "✅ Kabuk enjeksiyonu yüzeyi yok."

fmt-check:
	@echo "🔍 Rust biçimlendirme denetimi..."
	@if [ -d src ]; then cargo fmt --all -- --check; else echo "(src/ yok, atlandı)"; fi

qml-lint:
	@echo "🔍 QML sözdizimi denetimi..."
	@if command -v qmllint >/dev/null 2>&1; then qmllint ui/studio/*.qml ui/bar-plugin/Main.qml; else echo "⚠ qmllint bulunamadı, atlandı"; fi

fmt:
	cargo fmt --all

clippy:
	cargo clippy --all-targets -- -D warnings

test:
	cargo test

doctor:
	bash scripts/doctor.sh

