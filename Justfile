set shell := ["bash", "-uc"]

default: verify

verify: check-leaks fmt-check
	@echo "✅ Enyxma Record statik doğrulamaları geçti."

check-leaks:
	@echo "🔍 Sabit yol ve sızıntı denetimi yapılıyor..."
	@! grep -rnE '/home/|/run/user/[0-9]+' src nix 2>/dev/null || (echo "❌ HATA: Kod içinde sabit kullanıcı yolu tespit edildi!" && exit 1)
	@echo "✅ Sabit yol sızıntısı yok."

fmt-check:
	@echo "🔍 Rust biçimlendirme denetimi..."
	@if [ -d src ]; then cargo fmt --all -- --check; else echo "(src/ yok, atlandı)"; fi

fmt:
	cargo fmt --all

clippy:
	cargo clippy --all-targets -- -D warnings

test:
	cargo test

