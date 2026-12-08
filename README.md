# Discord Blocked Message Blocker

[English](#english) | [Türkçe](#türkçe)

---

## English

A lightweight, zero-dependency local script for the **Windows Discord Desktop app** (no Vencord or BetterDiscord required) that completely hides `"1 blocked message"` and `"ignored message"` placeholder rows from chat—leaving no empty gaps behind.

### Requirements
- Windows 10 / 11
- Official Discord Desktop app (`Discord`, `Discord PTB`, or `Discord Canary`)

### How to Run

1. **Download this repository**
   - Click **Code → Download ZIP** and extract it to a folder, **or** clone it with Git:
     ```bash
     git clone https://github.com/Khanette/discordblockedmessageblocker.git
     cd discordblockedmessageblocker
     ```
2. **Install**
   - Double-click **`install.bat`**.
   - If Discord is currently running, the script will automatically close and restart it so the changes take effect immediately.
3. **Check Status (Optional)**
   - Double-click **`status.bat`** to verify that the patch is `[ACTIVE]` and see the last runtime injection timestamp.
4. **Uninstall**
   - Double-click **`uninstall.bat`** at any time to restore Discord's `index.js` back to its exact original state and restart Discord.

#### Running via PowerShell (Alternative)
```powershell
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Install -RestartDiscord
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Status
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Uninstall -RestartDiscord
```

### How It Works
- Modern Discord Desktop builds disable `--remote-debugging-port` via Electron security fuses and obfuscate production CSS class names into random hashes.
- This script prepends a minimal Electron hook to your local `%LOCALAPPDATA%\Discord\app-*\modules\discord_desktop_core-*\discord_desktop_core\index.js`.
- On window/WebContents creation, it injects [`hide-blocked.css`](hide-blocked.css) and a lightweight React Fiber `MutationObserver` that detects `MESSAGE_GROUP_BLOCKED` and `MESSAGE_GROUP_IGNORED` groups directly from Discord's React props (independent of CSS hashes or UI language) and collapses their outer container cleanly.
- Makes **zero network requests**, never accesses tokens or account data, and is completely reversible.

### Notes
- **After Discord updates:** When Discord updates to a new version, `discord_desktop_core\index.js` may reset. Simply double-click **`install.bat`** again (re-running is idempotent and will not duplicate code).
- **Scope:** Only hides `"blocked message"` and `"ignored message"` rows. Replies from other users to blocked users remain visible.
- **Discord ToS:** Although this is a purely visual tweak, modifying local client files technically counts as a client modification under Discord's Terms of Service.

---

## Türkçe

**Windows Discord Masaüstü uygulaması** için (Vencord veya BetterDiscord kurmadan) tamamen lokal ve sıfır bağımlılıkla çalışan, sohbetteki `"1 blocked message"` / `"1 engellenen mesaj"` ve yoksayılan (`ignored`) mesaj uyarı satırlarını boşluk bırakmadan tamamen gizleyen script.

### Gereksinimler
- Windows 10 / 11
- Resmi Discord Masaüstü uygulaması (`Discord`, `Discord PTB` veya `Discord Canary`)

### Nasıl Çalıştırılır?

1. **Projeyi indirin**
   - Sayfanın üstünden **Code → Download ZIP** seçeneğiyle indirip bir klasöre çıkartın **veya** Git ile klonlayın:
     ```bash
     git clone https://github.com/Khanette/discordblockedmessageblocker.git
     cd discordblockedmessageblocker
     ```
2. **Kurulum**
   - **`install.bat`** dosyasına çift tıklayın.
   - Discord açıksa script uygulamayı otomatik olarak kapatıp yeniden başlatır ve değişiklik hemen aktif olur.
3. **Durum Kontrolü (İsteğe Bağlı)**
   - **`status.bat`** dosyasına çift tıklayarak yamanın `[ACTIVE]` olduğunu ve en son ne zaman enjekte edildiğini görebilirsiniz.
4. **Kaldırma**
   - İstediğiniz zaman **`uninstall.bat`** dosyasına çift tıklayarak Discord'un `index.js` dosyasını birebir orijinal haline döndürebilirsiniz.

#### PowerShell ile Çalıştırma (Alternatif)
```powershell
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Install -RestartDiscord
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Status
powershell -ExecutionPolicy Bypass -File .\hide-blocked.ps1 -Action Uninstall -RestartDiscord
```

### Nasıl Çalışır?
- Güncel Discord Masaüstü sürümlerinde Electron güvenlik sigortaları nedeniyle `--remote-debugging-port` devre dışıdır ve CSS sınıf isimleri rastgele hash'lere dönüştürülür.
- Bu script, yerel `%LOCALAPPDATA%\Discord\app-*\modules\discord_desktop_core-*\discord_desktop_core\index.js` dosyasının başına küçük bir Electron kancası ekler.
- Pencere oluşturulduğunda [`hide-blocked.css`](hide-blocked.css) dosyasını ve hafif bir React Fiber `MutationObserver` scriptini enjekte ederek `MESSAGE_GROUP_BLOCKED` ile `MESSAGE_GROUP_IGNORED` mesaj gruplarını doğrudan React prop'larından (dil ve CSS hash değişikliklerinden bağımsız olarak) tespit edip dış kapsayıcılarıyla birlikte gizler.
- **Hiçbir ağ isteği yapmaz**, token veya hesap verilerine erişmez ve tek tıkla geri alınabilir.

### Notlar
- **Discord güncellemesi sonrası:** Discord yeni bir sürüme güncellendiğinde `discord_desktop_core\index.js` sıfırlanabilir. Böyle bir durumda **`install.bat`** dosyasına tekrar çift tıklamanız yeterlidir (tekrar çalıştırmak kodu çoğaltmaz).
- **Kapsam:** Yalnızca engellenen ve yoksayılan mesaj bildirim satırlarını gizler; başkalarının engellenen kişiye verdiği yanıtlar (reply) görünmeye devam eder.
- **Discord ToS:** Yalnızca görsel bir değişiklik olsa da yerel istemci dosyasını düzenlediği için teknik olarak Discord Hizmet Şartları kapsamında istemci değişikliği (client modification) sayılır.
