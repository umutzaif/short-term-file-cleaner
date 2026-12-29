# Changelog

All notable changes to this project will be documented in this file.

## [3.5.0] - 2026-12-30

### Added
- **Korunan dosyaların kopyası saklanır**: Korumaya alınan her dosyanın bir kopyası `.system\vault` içinde tutulur.
  Dosya değiştikçe kopya arka planda güncellenir; koruma sürdükçe kopya da durur.
- **Silinen korunan dosya bildirimi**: Korunan bir dosya başka bir yoldan silinirse (ya da taşınırsa) uygulama bildirir:
  - **Kurtar** kopyayı eski yerine geri koyar, koruma sürer. Birden çok dosya varsa **Tümünü kurtar** çıkar.
  - **Sil** onay aldıktan sonra kopyayı ve korumayı kaldırır. Geri Dönüşüm Kutusu açıksa kopya, dosyanın kendi adı ve
    konumuyla kutuya gider.
  - Pencere arkadaysa Windows bildirimi de gösterilir. Uygulama kapalıyken silinenler sonraki açılışta bildirilir.
- Korunanlar sayfasında her dosyanın kopya durumu ve kopyaların kapladığı toplam alan görünür.

### Changed
- Korunan dosyalar İnceleme ekranından silinemez; önce korumaları kaldırılmalıdır.
- "Eksikleri Temizle" yalnızca kopyası da bulunmayan kayıtları kaldırır.
- Takılı olmayan bir sürücüdeki korunan dosyalar silinmiş sayılmaz.

### Fixed
- Koruma listesi okunamazsa tüm dosyalar korumasız sayılıyordu. Artık listenin yedeği kullanılır; o da okunamazsa
  hiçbir dosya silinmez.
- En küçük pencerede Ayarlar'daki Kaydet düğmesi ekran dışında kalıyor, Hakkında'daki Denetle düğmesinin üstü örtülüyordu.

## [3.4.0] - 2026-10-14

### Added
- **Kazanılan alan istatistiği**: Genel Bakış'ta yeni "Kazanılan alan" kartı; silinen dosyaların toplam boyutu,
  temizlenen dosya sayısı ve bu ayki kazanç ("2,6 GB · 214 dosya temizlendi · bu ay 412 MB").
  - Hem Sil düğmesiyle hem otomatik temizlikle gerçekten silinen dosyalar sayılır; silinemeyenler sayılmaz.
  - Veriler `.system\stats.json`'da tutulur (aylık döküm son 24 ay); güncellemelerde ve masaüstüne kurulumda korunur.
  - Sayaç bu sürümle başlar: önceki silmelerin boyutları kayıtlı olmadığından geriye dönük hesaplanmaz.
- Silme özeti penceresi bu silmeyle birlikte toplam kazanılan alanı da gösterir.

## [3.3.0] - 2026-10-14

### Added
- **Ek klasörler**: Yeni **Klasörler** sayfasından short-term-files dışındaki klasörler (ör. İndirilenler) takibe
  alınabilir. Bu klasörlerdeki dosyalar da incelenir, korunabilir ve otomatik temizlenir; İnceleme ekranında
  hangi klasörden geldikleri görünür.
  - Eklenen klasördeki dosyaların süresi klasörün eklendiği andan başlar; mevcut dosyalar hemen silinmez.
  - Sürücü kökleri, Windows/Program Files/AppData ve kullanıcı klasörünün, Masaüstü'nün, Belgeler'in tamamı
    eklenemez; iç içe veya tekrar eklemeler engellenir.
  - Silme ve koruma, yalnızca takip edilen klasörlerin içindeki dosyalara izin verir.

### Fixed
- Ayarlar'daki Tema satırında, pencere dar olduğunda açıklama metni "Gece" düğmesinin üstünü örtüyordu.
  Ayar satırlarındaki etiketler artık her zaman düğmelerin arkasında kalıyor ve tema açıklaması düğmelerle çakışmıyor.

## [3.2.1] - 2026-10-14

### Fixed
- Hakkında sayfasındaki güncelleme kartında, yeni sürüm notu uzun olduğunda metin "Denetle" düğmesinin altına
  taşıyordu; artık sığmayan kısım "…" ile kısaltılıyor.

## [3.2.0] - 2026-10-14

### Added
- **Uygulama içi güncelleme**: Açılışta GitHub'daki son sürüm arka planda (arayüzü dondurmadan) denetlenir.
  Yeni sürüm varsa Genel Bakış'ta normalde gizli olan **Güncelle** düğmesi görünür, Hakkında sayfasında sürüm
  notlarıyla birlikte gösterilir. Güncelleme yerinde kurulur ve uygulama yeniden başlar. Ayarlar, koruma listesi,
  loglar ve kullanıcı dosyaları korunur. Çalışan exe `.system\_old`'a alınır, bir hata olursa önceki sürüm
  geri yüklenir. Güncelse Hakkında'da "Sürüm x.x.x · Güncel" yazar, elle **Denetle** de yapılabilir.
- **Tema seçimi**: Ayarlar'da **Gece**, **Gündüz** ve **Sistem** (Windows renk ayarını izler). Pencere başlığı,
  kaydırma çubukları ve tüm özel kontroller temaya uyar.

### Changed
- Hakkında sayfasına güncelleme kartı eklendi.

## [3.1.0] - 2026-10-14

### Added
- **`Dosya Temizleyici.exe`**: Uygulama artık çift tıklanan bir exe. PowerShell motorunu kendi süreci içinde
  barındırır; ayrı bir `powershell.exe` başlatılmadığı için PowerShell penceresi hiçbir koşulda açılmaz.
  Görev çubuğunda ve Görev Yöneticisi'nde uygulamanın adı ve simgesi görünür. "Run with PowerShell" gerekmez.
- **Kurulum sihirbazı** (ilk açılış): Oturum açılışında başlatma, masaüstü kısayolu ve klasör simgesi,
  hepsi varsayılan olarak açık. ZIP başka bir yere açıldıysa uygulama kendini Masaüstü\short-term-files'a kurar.
- **Yeni simgeler**: Uygulama için kum saati simgesi (eski çöp kutusu/silgi yerine), `short-term-files` klasörü
  için masaüstünde kolayca fark edilen saat rozetli renkli klasör simgesi (`desktop.ini`).
- **Animasyonlu silme geri bildirimi**: Sil'e basınca önce silinecek dosyaları gösteren onay ekranı, ardından
  her dosya gerçekten silindikçe dolan ilerleme halkası ve son silinenler listesi, sonunda çizilen onay işaretiyle
  "N dosya silindi · X MB yer açıldı" özeti. Silinemeyen dosyalar açıkça listelenir.
- Ayarlar: "Oturum açılışında her zaman göster", masaüstü kısayolu ve klasör simgesi düğmeleri.
- Oturum açılışında süresi dolan dosyalar silindiyse bilgi bildirimi.

### Changed
- **Oturum açılışında uygulama penceresi açılır** (varsayılan). Yalnızca PowerShell penceresi açılmaz.
  İstenirse Ayarlar'dan "yalnızca incelenecek dosya varsa aç" davranışına dönülebilir.
- **Tüm sistem dosyaları gizli `.system` klasöründe**: `MainApp.ps1`, `CHANGELOG.md`, `LICENSE`, simgeler ve derleme
  betikleri taşındı. Kökte yalnızca `Dosya Temizleyici.exe` kalır. README `.github/README.md`'ye taşındı.
- **Sistem dosyaları korunamaz/korumaları değiştirilemez**: Uygulama dosyaları listelerde görünmez; koruma
  listesine eklenemez, listeden kaldırılamaz ve silinemez. Eski sürümlerin koruma listesine eklediği uygulama
  dosyaları otomatik temizlenir, v1'in kökte bıraktığı `cleanup.log` `.system\cleanup-v1.log`'a taşınır.
- Otomatik başlatma görevi `Dosya Temizleyici.exe /startup` çalıştırır; eski görevler aynı klasördeyse otomatik
  taşınır (başka klasördeki kopyalara dokunulmaz).
- v3.0'ın `Launcher.exe` başlatıcısı kaldırıldı.

## [3.0.0] - 2026-10-13

### Fixed
- **Sil butonu bazı dosyaları silmiyordu**: Seçili dosyalar liste metninden `Split(" - ")` ile ayrıştırılıyordu;
  PowerShell 5.1'de bu, boşluk ve `-` karakterlerinin her birinde böldüğü için adında boşluk veya tire olan
  dosyalar hiç eşleşmiyor, silinmiyor ve ertesi gün yeniden listeleniyordu. Satırlar artık tam yolu doğrudan taşıyor.
- **Köşeli parantezli dosyalar silinmiyordu**: `Remove-Item -Path` `[ ]` karakterlerini joker olarak yorumluyordu
  (ör. `Arduino 328 [Proteus 8.9].pdsprj` her gün "silindi" diye loglanıp yerinde kalıyordu). Tüm dosya işlemleri
  artık `-LiteralPath` kullanıyor ve silme sonrası dosyanın gerçekten gittiği doğrulanıyor.
- **Açılışta PowerShell penceresi görünüyordu**: Görev artık `Launcher.exe` sessiz başlatıcısıyla çalışıyor
  (`CREATE_NO_WINDOW`); konsol penceresi hiç oluşmuyor. Eski görevler ilk açılışta otomatik taşınıyor.
- Görevin 5 dakikalık çalışma sınırı, inceleme penceresi açık bırakıldığında uygulamayı kapatıyordu; sınır kaldırıldı.
- "Şimdi Temizle" artık ayrı bir PowerShell penceresi açmıyor.

### Added
- **Tamamen yeni arayüz**: Koyu tema, kenar çubuğu menüsü, istatistik kartları, dosya yaşam döngüsü grafiği,
  dosya türü rozetleri, bildirimler, koyu başlık çubuğu ve yüksek DPI desteği.
- **Birleşik uygulama**: Açılış inceleme ekranı ile panel artık aynı pencere; incelemeden Genel Bakış, Korunanlar,
  Ayarlar ve Geçmiş'e geçilebilir.
- İnceleme ekranında **Tüm dosyalar** görünümü, seçili toplam boyut, çift tıklayarak klasörde gösterme.
- Korunanlar sayfasında **Dosya Ekle** ve **Eksikleri Temizle**.
- **Geri Dönüşüm Kutusu** seçeneği (`useRecycleBin`).
- Silme öncesi onay penceresi.
- **Başlat menüsü kısayolu**.
- Log dosyası 1 MB'ı aşınca otomatik kırpılıyor.

### Changed
- Dosya yaşı, oluşturma ve değiştirme tarihlerinden yenisine göre hesaplanıyor (klasöre kopyalanan eski dosyalar
  hemen silinmez).
- Ortak mantık `.system/Core.ps1` içinde toplandı; `ConfigEditor.ps1` kaldırıldı (Ayarlar sayfası yerini aldı).
- Tarama gizli/sistem öğelerini, `.git` klasörünü ve bağlantı noktalarını (junction) atlıyor.

## [2.0.0] - 2026-02-04

### Added
- **Main GUI Application** (MainApp.ps1)
  - Tab-based interface with 5 sections
  - One-click installation and uninstallation
  - Real-time status monitoring
  - Manual cleanup trigger
  - Settings editor
  - Protected files manager
  - Log viewer
  
- **Advanced Configuration System**
  - Customizable warning days
  - Customizable auto-deletion days
  - JSON-based configuration
  
- **Two-Stage Deletion**
  - Warning stage (configurable days)
  - Auto-deletion stage (configurable days)
  
- **File Protection System**
  - Protect files from auto-deletion
  - Manage protected files via GUI
  - JSON-based protection list
  
- **Enhanced Cleanup Dialog**
  - Checkbox-based file selection
  - Three action buttons: Delete / Skip / Protect
  - Relative path display
  - File age and size information

### Changed
- Reorganized scripts into `.system` folder
- Improved user interface with modern Windows Forms
- Enhanced logging system

## [1.0.0] - 2026-02-03

### Added
- Initial release
- Basic file cleanup functionality
- Recursive folder scanning
- Windows Task Scheduler integration
- Simple GUI for file deletion confirmation
- Logging system
