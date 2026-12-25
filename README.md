# DERİN KUYU — Pixel-Art SRT Mağaracılık Oyunu (Godot 4.8)

Toroslar'ın derin karstik düdeninde **Tek İp Tekniği (SRT)** ile dikey kuyulara in, **Y-Belay** kur, karma **5 adımlı ara istasyon (rebelay)**, yönlendirici (deviation), ip düğümü ve yatay **takılgeç** geçişlerini güvenle tamamla, uzun yeraltı sularında **şişme botla** kürek çek, dar geçitlerden `S` ile sürün ve **6 ölçüm noktasını** haritala.

### Canlı Oyna (Godot 4.8 WebAssembly — GitHub Pages)
👉 **[https://balemre16.github.io/cavingsimulator/](https://balemre16.github.io/cavingsimulator/)**

---

### Özellikler
- **Godot 4.8 Motoru & `better-ui` Arayüzü:** `384×216` keskin pixel-art `SubViewport` + `1280×720` Türkçe arayüz, renkli dinamik kafa lambası ışıklandırması (`BLEND_MODE_MUL`) ve harici ses dosyası olmadan `AudioStreamGenerator` prosedürel mağara sesleri.
- **Gerçekçi SRT Mekanikleri:**
  - **Y-Belay Kurulumu (`E`):** Kuyu başında çift spit Y-Belay kurulumu ve doğrudan kurulan hattan inişe devam.
  - **Desandör (Stop) İniş & Fren Kontrolü (`R`, `S`, `Shift`):** Isınma ve sürtünme noktası (rub point) halat aşınması.
  - **Cumar Sistemi ile Tırmanış (`Q`, `W`, `Space`):** Croll + el cumarı ile ritmik tırmanış ve kuyu başında güvenli çıkış.
  - **Karma 5 Adımlı Ara İstasyon (Rebelay) Geçişi (`1–5`):** Her boltta seçenekler rastgele karıştırılır (kısa göbek bağı -> el cumarı -> desandör -> göbek bağı alma -> cumar alma); yanlış sıra seçilirse emniyet için bolt geçişi baştan başlar. Her boltta uzatılmış U-şeklinde bolt payı (loop) bulunur.
  - **Çift Yönlü Yatay Takılgeç (`E` / `R`, `A`/`D`):** Dikey ipten takılgeçe geçerken önce uzun ve kısa göbek bağlarını bağla -> desandörden çık -> ara loopları el cumarıyla geç; çıkışta ayaklar anında yere basar.
  - **Yönlendirici (Deviation — karabin), İp Düğümü (Kelebek Düğüm) & Sarkaç.**
- **Atmosfer & Keşif:**
  - **Sulu Geçişler:** Kısa su birikintileri yürünerek, uzun yeraltı deresi ve Büyük Sifon Gölü **şişme mağara botuyla** (`E`, `A`/`D`) geçilir.
  - **Kademeli Pil/Işık Azalması & Üçgen Mumlu Gri Çadır Kampları:** Pil yavaşça azaldıkça kafa lambası ışığı kademeli zayıflar; ortasında mum yanan üçgen gri çadır kamplarında (`E`) pil `%100` yenilenir.
  - `S` ile eğilme/sürünme (otomatik kalkma), sisli mağara topografyası haritası (`M`), köşe minimap ve 9 bölümlük Türkçe **SRT El Kitabı** (`H`).

### Yerel Olarak Çalıştırma (Godot 4.8)
- Windows'ta `OYNA_GODOT.bat` dosyasına çift tıklayın, **veya**
- Godot 4.8 editöründe `godot/project.godot` dosyasını açıp `F5` ile çalıştırın.
