# Member B — 10 Dakikalık Sunum Konuşma Metni (Slayt Slayt)

**Konu:** 4 Aşamalı Boru Hatlı Yığın İşlemcisinde Kontrol Birimi, Komut Çözücü, Hazard Yönetimi ve 7 Durumlu Hibrit FSM  
**Modüller:** `rtl/control_unit.v`, `rtl/id_ex_register.v`, `tb/tb_control_fsm.v`  
**Hedef Süre:** 10 dakika (~130 kelime/dakika doğal anlatım hızı)

---

## Slayt 1: Giriş ve Member B'nin Rolü (0:00 – 1:00)

**Slaytta Ne Olmalı?**
- Başlık: *Kontrol Birimi (FSM), Hazard Yönetimi ve ID/EX Boru Hattı*
- 4 aşamalı boru hattı şeması (`IF → ID → EX → WB`) üzerinde **ID aşaması** ve kontrol sinyalleri vurgulanmış.
- Sorumlu olunan dosyalar: `control_unit.v`, `id_ex_register.v`, `tb_control_fsm.v`.

**Konuşma Metni:**
> Merhaba, ben [Adın]. 4 aşamalı boru hatlı yığın işlemcisi projesinde **Member B** olarak işlemcinin kontrol mekanizmasından sorumluyum.
>
> Boru hatlı bir işlemcide veri yolunun doğru çalışması tek başına yeterli değil; hangi komutun ne zaman ilerleyeceğine, veri çakışması olduğunda boru hattının nasıl duraklatılacağına, dallanma alındığında yanlış yoldaki komutların nasıl temizleneceğine ve hata ya da `HALT` durumunda sistemin nasıl güvenli şekilde duracağına karar veren bir "beyne" ihtiyacımız var.
>
> Benim tasarladığım iki temel RTL modülü var: birincisi komut çözücü, hazard/hata algılama ve 7 durumlu hibrit FSM'i içeren **`control_unit.v`**, ikincisi ise çözülen kontrol sinyallerini ve yığın operandlarını `EX` aşamasına aktaran **`id_ex_register.v`**. Şimdi bu bileşenlerin tasarım detaylarını adım adım anlatacağım.

---

## Slayt 2: Komut Formatı, Çözücü (Decoder) ve `ID/EX` Yazmacı (1:00 – 2:30)

**Slaytta Ne Olmalı?**
- 16-bit sabit komut formatı kutusu: `[15:12] Opcode (4 bit)` | `[11:8] Reserved (4 bit)` | `[7:0] Imm8 / Branch Target (8 bit)`
- 10 zorunlu komutun gruplanmış özet tablosu:
  - **0-Operand / Stack-Type:** `NOP`, `POP`, `ADD`, `SUB`, `AND`, `OR`, `HALT`
  - **Immediate-Type (I-Type benzeri):** `PUSH imm8`
  - **Jump/Branch-Type (J-Type benzeri):** `JMP addr8`, `JZ addr8`
- `ID/EX` balon (bubble) kuralı: `ex_valid=0, ex_stack_op=STACK_NONE`.

**Konuşma Metni:**
> Öncelikle `ID` aşamasındaki komut çözücüyle başlayalım. İşlemcimiz yığın mimarili olduğu için klasik MIPS veya RISC-V'teki gibi `rs, rt, rd` yazmaç alanlarına sahip değil. Tüm komutlarımız tek bir 16-bitlik sabit formatta: üst 4 bit opcode, orta 4 bit ayrılmış, alt 8 bit ise immediate veya dallanma adresi.
>
> `control_unit.v` içindeki kombinasyonel decoder, `id_opcode` değerine bakarak 10 zorunlu komut için `alu_op`, `stack_op`, `uses_stack`, `writes_stack`, `is_jmp`, `is_jz`, `is_halt` ve `min_depth` sinyallerini üretir. Örneğin `ADD, SUB, AND, OR` komutları yığından 2 eleman okuduğu için `uses_stack=1` ve `min_depth=2` olur. `PUSH` ise yığını okumaz, sadece yazar; `imm8` alanı ALU'da 16-bit'e işaret genişletilir. Tanımsız opcode'lar ve devre dışı bırakılan bonus komutlar ise doğrudan `dec_illegal_op=1` bayrağını kaldırır.
>
> Çözülen bu sinyaller, yığından okunan `TOS` ve `NOS` değerleriyle birlikte **`id_ex_register.v`** üzerinden `EX` aşamasına geçer. Reset, flush veya geçersiz komut (`!id_valid`) geldiğinde bu yazmaç güvenli bir **balon (bubble)** üretir; yani `ex_valid=0` ve `ex_stack_op=STACK_NONE` yaparak boru hattının geri kalanında yığının yanlışlıkla değiştirilmesini engeller.

---

## Slayt 3: Veri Çakışması (Data Hazard) ve Neden Tam 1 Çevrim Stall? (2:30 – 4:15)

**Slaytta Ne Olmalı?**
- Hazard formülü: `hazard = id_valid && dec_uses_stack && ex_valid && (ex_stack_op != STACK_NONE)`
- `PUSH 5`, `PUSH 3`, `ADD`, `HALT` 8 çevrimlik boru hattı tablosu (4. çevrimde tek balon vurgulu).
- Stall anı kontrol vektörü: `pc_en=0, ifid_en=0, idex_flush=1, exwb_flush=0`.

**Konuşma Metni:**
> Boru hattındaki ilk büyük problemimiz **veri çakışması**, yani RAW (Read After Write) hazard'ı. Bir komut `EX` aşamasındayken yığını değiştirecekse—örneğin `PUSH 3` henüz `WB`'de yığına yazılmamıştır. Aynı çevrimde `ID` aşamasındaki `ADD` komutu `TOS` ve `NOS`'u okumaya kalkarsa eski veriyi okuyacaktır.
>
> Burada kritik bir tasarım sorusu çıkıyor: **Neden 2 çevrim değil de tam 1 çevrim stall yetiyor?**
> Cevap, Member C ile ortak tasarladığımız donanımsal yığının **write-through** özelliğinde. `PUSH 3` bir sonraki çevrimde `WB` aşamasına geçtiği anda, yazacağı değer aynı çevrim içinde kombinasyonel olarak `TOS` çıkışına yansır. Dolayısıyla yalnızca `EX → ID` çakışmasında 1 çevrim beklemek yeterlidir.
>
> Tabloda gördüğünüz gibi 4. çevrimde `ADD` `ID`'de, `PUSH 3` `EX`'teyken `hazard` sinyali 1 olur. Kontrol birimi **aynı çevrimde** `pc_en=0` ve `ifid_en=0` ile `PC` ve `IF/ID`'yi dondurur, `idex_flush=1` ile `EX`'e bir balon enjekte eder; ancak `exwb_flush=0` bırakır ki `PUSH 3` `WB`'ye ilerleyebilsin. 5. çevrimde `PUSH 3` artık `WB`'dedir, `ADD` güncel `TOS=3` ve `NOS=5` değerlerini alır ve akış devam eder. Ayrıca ardışık `PUSH` komutları yığını okumadığı için (`uses_stack=0`) **sıfır stall** ile akar.

---

## Slayt 4: Kontrol Çakışması (Control Hazard) ve 2 Çevrim Dallanma Cezası (4:15 – 5:45)

**Slaytta Ne Olmalı?**
- `EX`'te `JZ` veya `JMP` alındığı andaki boru hattı diyagramı:
  - `IF` (PC+2, yanlış yol) → `ifid_flush=1` (Kırmızı/İptal)
  - `ID` (PC+1, yanlış yol) → `idex_flush=1` (Kırmızı/İptal)
  - `EX` (`JZ`, doğru komut) → `exwb_flush=0` (Yeşil/WB'ye geçer ve TOS'u pop eder!)
- Dallanma anı sinyalleri: `pc_en=1, pc_load=1, ifid_flush=1, idex_flush=1, exwb_flush=0`.

**Konuşma Metni:**
> İkinci büyük problemimiz **kontrol çakışması**, yani `JMP` ve `JZ` dallanmaları. Dallanma kararı `branch_unit` tarafından **`EX` aşamasında** verilir; çünkü `JZ` için `TOS == 0` kontrolü gereklidir.
>
> Dallanmanın alındığı o çevrimde boru hattına baktığımızda, yanlış yoldan 2 komutun çoktan içeri girdiğini görürüz: biri `ID` aşamasında (`PC+1`), diğeri `IF` aşamasında (`PC+2`). Bu iki komutun yığını bozmaması için kontrol birimimiz aynı çevrimde `pc_load=1` ile `PC`'yi hedef adrese yükler, `ifid_flush=1` ve `idex_flush=1` ile iki yanlış yol komutunu balona çevirir. Bu yüzden alınan her dallanmanın cezası **tam 2 çevrimdir**; alınmayan `JZ` komutunda ise hiç flush yapılmaz, ceza sıfırdır.
>
> Burada özellikle dikkat çekmek istediğim bir nokta var: `branch_taken = 1` iken **`exwb_flush = 0`** bırakılır. Çünkü o an `EX`'te bulunan `JZ` komutunun kendisi `WB` aşamasına geçip test ettiği `TOS` değerini yığından **pop** etmelidir. Eğer `exwb_flush`'ı da 1 yapsaydık, `JZ` yığını temizleyemezdi.

---

## Slayt 5: Kontrol Birimi İç Mimarisi ve Neden FSM? (5:45 – 7:00)

**Slaytta Ne Olmalı?**
- `docs/member_b_fsm_diagram.html` içindeki **2. Diyagram (İç Mikro-Mimari Blok Diyagramı)**.
- 4 blok: Decoder → Hazard/Error Detector (`depth_eff`) → Öncelik Kodlayıcı (`P1 > P2 > P3 > P4`) → 3-bit FSM Durum Yazmacı.

**Konuşma Metni:**
> Peki, "sadece kombinasyonel bir kontrol birimi yetmez miydi, neden FSM tasarladık?" sorusuna gelelim.
>
> Boru hatlı bir işlemcide tek çevrimde bitmeyen, **zamana yayılan ve kalıcı (sticky)** durumlar vardır:
> Birincisi, `HALT` komutu `ID`'ye geldiğinde işlemciyi anında kapatamayız; çünkü `EX` ve `WB` aşamalarında hâlâ bitmemiş eski komutlar vardır. Bunlar tamamlanana kadar işlemciyi `S_DRAIN` durumunda tutmamız, ancak `ex_valid=0` ve `wb_valid=0` olduğunda `S_HALTED` durumuna geçmemiz gerekir.
> İkincisi, taşma (`overflow`), boş yığın (`underflow`) veya geçersiz opcode hatası oluştuğunda işlemci reset gelene kadar kalıcı olarak `S_ERROR` durumunda kilitlenmeli, `PC` ve yığını dondurmalıdır.
>
> Blok diyagramda gördüğünüz gibi kontrol birimimiz 4 alt bloktan oluşur: Decoder, `depth_eff` kullanan Hazard/Hata algılayıcı, katı bir öncelik kodlayıcı ve 3-bitlik FSM durum yazmacı. Öncelik sıramız kesin olarak **`error > branch_taken > hazard > HALT`** şeklindedir.

---

## Slayt 6: 7 Durumlu Hiyerarşik Hibrit Mealy/Moore FSM ve Kritik Köşe Durumları (7:00 – 8:45)

**Slaytta Ne Olmalı?**
- `docs/member_b_fsm_diagram.html` içindeki **1. Diyagram (Hiyerarşik 7 Durumlu Hibrit Mealy/Moore FSM)**.
- Sağ/alt köşede 3 kritik karar kutusu: **Karar #1 (Mealy/Moore)**, **Karar #2 (`S_DRAIN → S_FLUSH`)**, **Karar #4 (Yanlış Yol Hata Bastırma)** + **Combinational Loop Önlemi**.

**Konuşma Metni:**
> Şimdi FSM diyagramımıza yakından bakalım. 7 durumumuz var: `S_RESET`, aktif yürütme grubundaki `S_RUN`, `S_STALL`, `S_FLUSH`, boşaltma durumu `S_DRAIN` ve iki kalıcı son durum olan `S_HALTED` ile `S_ERROR`.
>
> Bu FSM'i özellikle **Hibrit Mealy + Moore** olarak tasarladık:
> - `halted=1` ve `stack_freeze=1` gibi kalıcı sinyaller **Moore** çıkışıdır, doğrudan durumdan üretilir.
> - `stall` ve `flush` sinyalleri ise **Mealy** çıkışıdır; yani `hazard` veya `branch_taken` geldiği **aynı çevrimde** aktif olur. Sadece Moore kullansaydık 1 çevrim gecikme yaşanır ve yanlış yol komutu `EX`'e kaçardı. `S_STALL` ve `S_FLUSH` durumları ise hem geçiş takibini hem de dalga formunda hata ayıklamayı netleştirir.
>
> Tasarımda özellikle çözdüğümüz **3 kritik köşe durumu** var:
> 1. **Karar #2 (`S_DRAIN → S_FLUSH`):** Diyelim ki `EX`'te bir `JZ` komutu var ve arkasından yanlış yolda bir `HALT` gelip FSM'i `S_DRAIN`'e soktu. Eğer `JZ` alınırsa `branch_taken` önceliklidir; `HALT`'ın yanlış yolda olduğu anlaşılır ve FSM `S_DRAIN`'den `S_FLUSH`'a geçerek programı çalıştırmaya devam eder.
> 2. **Karar #4 (Yanlış Yol Hata Bastırma):** `branch_taken = 1` iken `ID`'deki yanlış yol komutu geçersiz bir opcode veya boş yığında `ADD` olabilir. Bu komut zaten iptal edileceği için `id_error = !branch_taken && (...)` mantığıyla bastırılır; ama `WB`'deki eski ve gerçek komutun hatası (`wb_error`) asla bastırılmaz.
> 3. **Combinational Loop Önlemi:** Hata tespit edildiği geçiş anında `stack_freeze = 0` tutulur, yalnızca kayıtlı `S_ERROR` durumuna geçildiğinde `stack_freeze = 1` olur. Böylece `control_unit` ile `hardware_stack` arasında kombinasyonel bir döngü oluşmasını donanımsal olarak engelledik.

---

## Slayt 7: Doğrulama — `tb_control_fsm.v` ve Dalga Formu (8:45 – 9:35)

**Slaytta Ne Olmalı?**
- `tb_control_fsm.v` test listesi (9 senaryo → `ALL PASS`).
- `tb_control_fsm.vcd` / `docs/tb_control_fsm.gtkw` dalga formundan `fsm_state`, `hazard`, `branch_taken`, `idex_flush`, `error`, `halted` geçişlerini gösteren net bir kesit.

**Konuşma Metni:**
> Tasarımın doğruluğunu kanıtlamak için kendi kendini kontrol eden (self-checking) **`tb_control_fsm.v`** testbench'ini yazdım. Bu testbench toplam 9 kapsamlı senaryoyu otomatik doğruluyor:
> - 10 zorunlu komut + tanımsız opcode'lar + balon için decoder doğruluk tablosu,
> - 7 FSM durumunun tamamı ve aralarındaki geçişler,
> - Aynı çevrimde çalışan Mealy stall ve flush çıkışları,
> - Aynı anda birden fazla olay geldiğinde öncelik çakışmaları (`error > branch > hazard > HALT`),
> - `S_DRAIN` içindeyken dallanma gelmesi (Karar #2),
> - `branch_taken=1` iken yanlış yol ID hatasının bastırılması (Karar #4),
> - `S_ERROR` ve `S_HALTED` durumlarının reset gelene kadar kalıcı kalması,
> - Ve `id_ex_register` modülünün normal latch ve balon davranışları.
>
> Hem birim testimiz `tb_control_fsm` hem de tüm modüllerin birleştirildiği sistem testi `tb_system_all` hatasız şekilde **ALL PASS** vermektedir.

---

## Slayt 8: Özet ve Kapanış (9:35 – 10:00)

**Slaytta Ne Olmalı?**
- 4 maddelik özet:
  1. **1 çevrim Data Hazard** (write-through uyumlu)
  2. **2 çevrim Branch Penalty** (`JZ` pop'unu koruyarak)
  3. **7 Durumlu Hibrit Mealy/Moore FSM** (öncelikli, köşe durumları korumalı, döngüsüz)
  4. **%100 Self-Checking Doğrulama** (`ALL PASS`)

**Konuşma Metni:**
> Özetlemek gerekirse, Member B kapsamında tasarladığımız kontrol birimi ve `ID/EX` yazmacı; 1 çevrimlik minimum veri çakışması cezası, 2 çevrimlik temiz dallanma yönetimi, yanlış yol hatalarına ve yanlış yol `HALT`'larına dayanıklı 7 durumlu hibrit FSM mimarisiyle işlemcimizin güvenilir ve öngörülebilir çalışmasını sağlamaktadır. Dinlediğiniz için teşekkür ederim, sorularınızı alabilirim.

---

## Bonus: Jüri Soru-Cevap Kopya Kağıdı

1. **"Sizin işlemcinizde R-type, I-type, J-type komutlar hangileri?"**
   - İşlemcimiz yığın (stack / 0-operand) mimarili olduğu için MIPS/RISC-V'teki gibi yazmaç alanlı R/I/J formatları yoktur; tüm komutlar tek 16-bit formattadır (`[15:12] opcode`, `[11:8] reserved`, `[7:0] imm8/addr8`). Ancak işlevsel olarak eşleştirirsek: `ADD/SUB/AND/OR/POP/NOP/HALT` → **0-operand (R-type karşılığı)**, `PUSH imm8` → **I-type karşılığı**, `JMP addr8` ve `JZ addr8` → **J-type (dallanma) karşılığı**dır.
2. **"Neden `S_RUN`, `S_STALL`, `S_FLUSH` Verilog'da aynı `case` bloğunda?"**
   - Çünkü Mealy mimarisi sayesinde karar her çevrimdeki güncel olaylara (`error`, `branch`, `hazard`, `halt`) göre anında verilir. Örneğin bir stall çevriminde `EX`'teki eski bir `JZ` alınırsa, `S_STALL` içinden doğrudan `S_FLUSH`'a geçebilmeliyiz. Aynı blokta olmaları bu öncelik geçişlerini hem eksiksiz hem de sade tutar.
3. **"`depth_eff_total` neden gerekiyor, sadece stack'in kendi `depth`'i yetmez miydi?"**
   - Hayır, çünkü `ID` aşamasında overflow/underflow kontrolü yaparken `EX` ve `WB` aşamalarında yığını değiştirecek ama henüz yazılmamış komutlar olabilir. `depth_eff_total` bu bekleyen komutların etkisini önceden hesaba katarak yanlış alarmı veya kaçırılan taşmayı önler.
