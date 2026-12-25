# DERİN KUYU — Pixel-Art SRT Mağaracılık Oyunu

Toroslar'ın derin karstik düdeninde **Tek İp Tekniği (SRT)** ile dikey kuyulara in, ara istasyon (rebelay), yönlendirici (deviation), ip düğümü ve yatay **takılgeç** geçişlerini güvenle tamamla, dar geçitlerden sürün ve **6 ölçüm noktasını** haritala.

### Canlı Oyna (GitHub Pages)
👉 **[https://balemre16.github.io/cavingsimulator/](https://balemre16.github.io/cavingsimulator/)**

---

### Özellikler
- **5 Bölgeli Karstik Mağara (120×96 karo):** Giriş Galerisi, İlk Kuyu (25m), Sürtünme Bacası, Düğüm Kuyusu & Sarkaç Galerisi, Kristal Salon & Büyük Sifon.
- **Gerçekçi SRT Mekanikleri:**
  - **Y-Belay Kurulumu (`E`):** Kuyu başında çift spit Y-Belay kurulumu ve doğrudan kurulan hattan inişe devam.
  - **Desandör (Stop) İniş & Fren Kontrolü (`R`, `S`, `Shift`):** Isınma ve sürtünme noktası (rub point) halat aşınması.
  - **Frog Sistemi ile Tırmanış (`Q`, `W`, `Space`):** Croll + el cumarı ile ritmik tırmanış.
  - **5 Adımlı Ara İstasyon (Rebelay) Geçişi (`1–5` veya Rehberli modda `E`):** Kısa göbek bağı → el cumarı (üst ip, çift emniyet) → desandör (alt ip + kilit) → göbek bağı alma → cumar alma.
  - **Yatay Takılgeç (`R` / `E`, `A`/`D`):** Uzun + kısa göbek bağları bağlı yatay hareket, sonraki loopa geçmek için el cumarı ile geçiş.
  - **Yönlendirici (Deviation), İp Düğümü (Kelebek Düğüm) & Sarkaç (Pendulum).**
- **Atmosfer & Keşif:**
  - Kademeli pil tüketimine sahip dinamik kafa lambası (`F`: Düşük / Yüksek / Uzak Spot / Kapalı).
  - **Gergin Gri Tarp** yeraltı kamplarında (`E`) pil, enerji, ip onarımı ve checkpoint.
  - Sisli mağara topografyası haritası (`M`), köşe minimap, 9 bölümlük Türkçe **SRT El Kitabı** (`H`) ve Web Audio mağara sesleri (`N`).

### Yerel Olarak Çalıştırma
Kurulum veya build gerektirmez:
- Windows'ta `OYNA.bat` dosyasına çift tıklayın, **veya**
- `index.html` dosyasını doğrudan tarayıcıda açın, **veya**
- `python -m http.server 8765` ile yerel sunucu başlatın.
