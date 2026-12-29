<div align="center">

<img src="screenshots/simge.png" width="96" alt="Kısa Süreli Dosya Temizleyici simgesi">

# Kısa Süreli Dosya Temizleyici

**Masaüstündeki geçici dosyalarınızı unutun. Süresi yaklaşanları size sorar, süresi dolanları kendisi temizler.**

[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-blue.svg)](https://www.microsoft.com/windows)
[![Version](https://img.shields.io/badge/sürüm-3.5.0-7c5cff.svg)](../.system/CHANGELOG.md)
[![License](https://img.shields.io/badge/lisans-MIT-green.svg)](../.system/LICENSE)

</div>

![Genel Bakış](screenshots/genel-bakis.png)

---

## 🚀 Kurulum (3 adım, teknik bilgi gerekmez)

1. **İndirin:** Bu sayfanın üstündeki yeşil **Code** düğmesi → **Download ZIP**.
2. **Açın:** ZIP dosyasına sağ tıklayın → **Tümünü ayıkla**.
3. **Çalıştırın:** Çıkan klasördeki **`Dosya Temizleyici.exe`** dosyasına çift tıklayın ve kurulum penceresinde **Kur**'a basın.

Kurulum penceresi şunları sizin için yapar (hepsi varsayılan olarak açıktır):

| Seçenek | Ne yapar? |
|---------|-----------|
| **Oturum açılışında başlat** | Bilgisayar her açıldığında uygulama açılır ve süresi dolan dosyaları temizler |
| **Masaüstüne kısayol ekle** | Uygulamayı masaüstünden tek tıkla açarsınız |
| **Klasöre özel simge ver** | `short-term-files` klasörü masaüstünde saat simgesiyle kolayca fark edilir |

Uygulama kendini **Masaüstü › short-term-files** klasörüne kurar. Geçici dosyalarınızı bu klasöre atmanız yeterli.

> **"Windows kişisel bilgisayarınızı korudu" uyarısı görürseniz:** Bu, internetten indirilen ve dijital imzası olmayan uygulamalar için çıkan standart bir uyarıdır. **Ek bilgi → Yine de çalıştır**'a tıklayın. Uygulamanın tüm kaynak kodu bu depoda açıktır.

---

## 🧭 Nasıl çalışır?

| Dosya yaşı | Ne olur? |
|-----------|----------|
| 0-6 gün | Hiçbir şey; dosya yeni |
| 7-13 gün | Uygulama açılışta size sorar: **Sil**, **Koru** ya da **Atla** |
| 14+ gün | Korunmuyorsa otomatik olarak silinir |

Süreleri **Ayarlar** sayfasından değiştirebilirsiniz. Dosya yaşı, dosyanın oluşturulma ve değiştirilme tarihlerinden yenisine göre hesaplanır. Böylece klasöre kopyaladığınız eski bir dosya hemen silinmez.

### İnceleme ekranı
Oturum açıldığında incelenecek dosya varsa uygulama bu sayfayla açılır. Soldaki menüden diğer tüm sayfalara geçebilirsiniz.

![İnceleme](screenshots/inceleme.png)


| Onay | İlerleme | Sonuç |
|:---:|:---:|:---:|
| ![Onay](screenshots/silme-onay.png) | ![İlerleme](screenshots/silme-ilerleme.png) | ![Sonuç](screenshots/silme-tamam.png) |

### Ayarlar ve tema
Uyarı ve otomatik silme süreleri, Geri Dönüşüm Kutusu seçeneği, açılış davranışı, masaüstü kısayolu, klasör simgesi ve **tema**. Tema seçenekleri: **Gece**, **Gündüz** ya da Windows'un renk ayarını izleyen **Sistem**.

![Ayarlar](screenshots/ayarlar.png)

| Gündüz teması |
|:---:|
| ![Gündüz teması](screenshots/genel-bakis-gunduz.png) |

---

## 🛡️ Korunan dosyalar

Bir dosyayı koruduğunuzda uygulama onun bir **kopyasını** da saklar ve dosya değiştikçe kopyayı günceller. Dosya Gezgini'nden veya başka bir programdan silinirse size bildirir:

| Seçenek | Ne yapar? |
|---------|-----------|
| **Kurtar** | Kopyayı dosyanın eski yerine geri koyar; koruma sürer |
| **Sil** | Kopyayı ve korumayı kaldırır. Geri Dönüşüm Kutusu açıksa kopya kutuya gider, kapalıysa kalıcı olarak silinir |

![Silinen korunan dosya bildirimi](screenshots/korunan-kurtar.png)

- Kopyalar uygulama açıkken güncellenir. Uygulama kapalıyken silinen dosyalar bir sonraki açılışta bildirilir; o sırada yapılmış ama kopyaya geçmemiş son değişiklikler kurtarılamaz.
- Kopyalar aynı bilgisayarda (`.system\vault`) şifrelenmeden durur ve diskte yer kaplar. Disk arızasına karşı **yedek yerine geçmez**.

---

## 📂 Ek klasörler

`short-term-files` dışında, örneğin **İndirilenler** gibi istediğiniz klasörleri de takip ettirebilirsiniz: **Klasörler → Klasör Ekle**. Eklenen klasörlerdeki dosyalar da süreleri dolunca İnceleme ekranında size sorulur, korunabilir ve otomatik temizlenir.

- **Güvenli başlangıç:** Eklenen klasördeki dosyaların süresi, klasörün eklendiği andan başlar. Klasörde yıllardır duran dosyalar bile hemen silinmez; önce incelemenize sunulur.
- **Korunan konumlar:** Sürücü kökleri (ör. `C:\`), Windows, Program Files, AppData ile kullanıcı klasörünün, Masaüstü'nün ve Belgeler'in tamamı eklenemez.
- **Takipten çıkarmak** klasörü veya dosyaları silmez; yalnızca denetimi durdurur.

![Klasörler](screenshots/klasorler.png)

---

## 🔄 Güncellemeler

Yeni bir sürüm çıktığında uygulamayı silip yeniden indirmeniz **gerekmez**:

1. Uygulama her açıldığında GitHub'daki son sürümü arka planda denetler.
2. Yeni sürüm varsa **Genel Bakış**'ta yeşil bir **Güncelle** düğmesi belirir. Hakkında sayfasında da sürüm notları görünür.
3. Düğmeye basınca yeni sürüm indirilir, yerine kurulur ve uygulama kendini yeniden başlatır.

Ayarlarınız, korunan dosya listeniz, işlem geçmişiniz ve klasördeki dosyalarınız korunur. Kurulum sırasında bir sorun olursa önceki sürüm otomatik olarak geri yüklenir. Güncelseniz Hakkında sayfasında **"Sürüm x.x.x · Güncel"** yazar.

![Hakkında](screenshots/hakkinda.png)

> **3.1.0 veya daha eski bir sürüm kullanıyorsanız:** Bu sürümlerde güncelleyici yok. Bir kereliğine yeni sürümü indirip `Dosya Temizleyici.exe`'yi çalıştırın; ayarlarınız korunarak kurulur. Sonraki sürümler otomatik gelir.


---

## ✨ Özellikler

- **Tek tıkla açılan uygulama:** `Dosya Temizleyici.exe`, PowerShell penceresi açılmadan çalışır
- **Kurulum sihirbazı:** Otomatik başlatma, masaüstü kısayolu ve klasör simgesi varsayılan olarak açık
- **Akıllı iki aşamalı temizlik:** Önce sorar, sonra temizler
- **Gerçek dosya koruma:** Korunan dosyalar otomatik silinmez, birer kopyaları saklanır ve başka yoldan silinirlerse kurtarılabilir
- **Geri Dönüşüm Kutusu desteği:** İsterseniz dosyalar kalıcı silinmek yerine Geri Dönüşüm Kutusu'na gider
- **Korunan sistem dosyaları:** Uygulamanın kendi dosyaları gizli `.system` klasöründedir. Listelerde görünmez, silinemez ve korumaları değiştirilemez
- **Kazanılan alan istatistiği:** Silinen dosyaların toplam boyutu Genel Bakış'ta birikir ("2,6 GB · 214 dosya temizlendi · bu ay 412 MB")
- **Ek klasörler:** İndirilenler gibi başka klasörleri de takip ettirin
- **Tema seçimi:** Gece, Gündüz veya Windows ayarını izleyen Sistem teması
- **Uygulama içi güncelleme:** Yeni sürüm tek tıkla kurulur, ayarlar ve dosyalar korunur
- **İşlem geçmişi:** Yapılan her silme ve koruma işlemi kaydedilir

---

## 🗂️ Klasör yapısı

```
Masaüstü\short-term-files\
├── Dosya Temizleyici.exe      ← uygulama (çift tıklayın)
├── (sizin geçici dosyalarınız ve klasörleriniz)
│
└── .system\                   ← gizli sistem klasörü; uygulamanın tüm dosyaları burada
    ├── MainApp.ps1 · Core.ps1 · UiKit.cs · App.cs
    ├── assets\                (uygulama ve klasör simgeleri)
    ├── build\                 (geliştirici derleme betiği)
    ├── vault\                 (korunan dosyaların kopyaları)
    ├── config.json · protected-files.json · cleanup.log
    └── CHANGELOG.md · LICENSE
```

---

## 🐛 Sorun giderme

| Sorun | Çözüm |
|-------|-------|
| "Windows kişisel bilgisayarınızı korudu" uyarısı | **Ek bilgi → Yine de çalıştır** |
| Klasör simgesi değişmedi | Masaüstünde boş bir yere sağ tıklayıp **Yenile**'ye basın veya **Ayarlar → Klasör simgesi** |
| Bir dosya silinmedi | Başka bir programda açık olabilir. Ayrıntılar **Geçmiş** sayfasında |
| Açılışta her gün açılmasın | **Ayarlar → Oturum açılışında her zaman göster** seçeneğini kapatın; uygulama yalnızca incelenecek dosya olduğunda açılır |
| Otomatik başlatmayı kaldırmak | **Genel Bakış → Otomatik başlatma → Kapat** |
| Güncelleme denetlenemedi | İnternet bağlantınızı kontrol edip **Hakkında → Denetle**'ye basın |
| Uygulama açılmıyor | `.system\error.log` dosyasına bakın ve bir [sorun bildirin](https://github.com/umutzaif/short-term-file-cleaner/issues) |

---

## 🛠️ Geliştiriciler için

Uygulama Windows PowerShell 5.1 ve Windows Forms ile yazılmıştır. `Dosya Temizleyici.exe` küçük bir C# programıdır (`.system\App.cs`). PowerShell motorunu kendi süreci içinde barındırıp `.system\MainApp.ps1`'i çalıştırır. Ayrı bir `powershell.exe` başlatılmadığı için konsol penceresi oluşmaz, görev çubuğunda ve Görev Yöneticisi'nde uygulamanın kendi adı ve simgesi görünür.

```powershell
# Simgeleri üret ve exe'yi yeniden derle (.NET Framework'ün csc.exe'si kullanılır)
powershell -ExecutionPolicy Bypass -File .system\build\Build.ps1

# Komut satırı kurulum / kaldırma
powershell -ExecutionPolicy Bypass -File .system\Install.ps1
powershell -ExecutionPolicy Bypass -File .system\Uninstall.ps1
```

| Komut | Açıklama |
|-------|----------|
| `Dosya Temizleyici.exe` | Uygulamayı açar (ilk açılışta kurulum sihirbazı) |
| `Dosya Temizleyici.exe /startup` | Oturum açılışı modu: süresi dolanları siler, uygulamayı açar |
| `Dosya Temizleyici.exe /setup:autostart,desktop,foldericon` | Kurulum adımlarını doğrudan uygular |

Sürüm geçmişi: [.system/CHANGELOG.md](../.system/CHANGELOG.md)

---

## 📝 Lisans

MIT. Ayrıntılar için [.system/LICENSE](../.system/LICENSE).

<div align="center">

Made with ❤️ by [Umut Zaif](https://github.com/umutzaif)

</div>
