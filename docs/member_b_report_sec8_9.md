# Üye B – Kontrol Birimi (FSM), Hazard Yönetimi ve Rapor Bölümleri (Bölüm 8–9)

Bu belge, **4 Aşamalı Boru Hatlı Yığın İşlemcisi (IF → ID → EX → WB)** projesinde **Üye B**'nin sorumluluğundaki Rapor Bölüm 8, Rapor Bölüm 9, FSM diyagramı ve sunum/savunma hazırlığını içerir.

---

## Bölüm 8: Boru Hattı Çakışma (Hazard) ve Dallanma Yönetimi

### 8.1 Veri Çakışması (Data Hazard) ve 1 Çevrimlik Stall
İşlemcimiz **4 aşamalı boru hattına** sahiptir:
- **IF (Instruction Fetch):** `PC` ile komut belleğinden (`instruction_memory`) 16 bitlik komut okunur.
- **ID (Instruction Decode):** Komut çözülür (`control_unit`), donanımsal yığından (`hardware_stack`) kombinasyonel olarak `TOS` ve `NOS` okunur.
- **EX (Execute):** `ALU` işlemi yapılır (`alu.v`) ve dallanma kararı (`branch_unit.v`) hesaplanır.
- **WB (Write-Back):** Sonuç saat yükselen kenarında senkron olarak yığına yazılır (`hardware_stack.v`).

**Sorun (RAW – Read After Write):**
Bir komut `EX` aşamasındayken yığını değiştirecekse (`PUSH`, `POP`, `ADD`, `SUB`, `AND`, `OR`, `JZ` → `ex_stack_op != STACK_NONE`), sonucu henüz `WB`'de yığına yazılmamıştır. Aynı çevrimde `ID` aşamasındaki komut yığını okuyorsa (`ADD`, `SUB`, `AND`, `OR`, `JZ` → `dec_uses_stack = 1`), eski `TOS`/`NOS` değerlerini okur.

**Çözüm (Write-Through + 1 Çevrim Stall):**
- Donanımsal yığın (`hardware_stack.v`) **write-through** desteklediği için, bir komut `WB` aşamasına geçtiği anda yazacağı değer aynı çevrim içinde kombinasyonel olarak `TOS`/`NOS` çıkışlarına yansır.
- Bu nedenle yalnızca **EX → ID** çakışmasında **tam 1 çevrim stall** yeterlidir:
  ```verilog
  hazard = id_valid && dec_uses_stack && ex_valid && (ex_stack_op != `STACK_NONE);
  ```
- Stall anında (Mealy çıkışı, aynı çevrimde):
  - `pc_en = 0` (PC donar)
  - `ifid_en = 0` (`ID`'deki komut bir çevrim daha bekler)
  - `idex_flush = 1` (`ID/EX` yazmacına **balon / bubble** basılır: `valid = 0, stack_op = STACK_NONE`)
  - `exwb_flush = 0` (`EX`'teki komut normalce `WB`'ye ilerler)
- Bir sonraki çevrimde eski `EX` komutu artık `WB`'dedir (write-through ile güncel değeri sunar), `EX` ise balondur. Çakışma kalkar ve `ID`'deki komut doğru `TOS`/`NOS` ile yoluna devam eder.
- **Ardışık `PUSH` komutları:** `PUSH` yığını okumadığı için (`uses_stack = 0`) ardışık `PUSH`'lar **0 stall** (balonsuz, CPI ≈ 1) ile akar.

#### Örnek Çizelge: `PUSH 5`, `PUSH 3`, `ADD`, `HALT` (Tam 1 Stall)

| Çevrim | IF | ID | EX | WB | FSM / Olay |
|---|---|---|---|---|---|
| 1 | `PUSH 5` | — | — | — | `S_RUN` |
| 2 | `PUSH 3` | `PUSH 5` | — | — | `S_RUN` |
| 3 | `ADD` | `PUSH 3` | `PUSH 5` | — | `S_RUN` (`PUSH 3` okumaz → 0 stall) |
| 4 | `HALT` | `ADD` | `PUSH 3` | `PUSH 5` | **HAZARD!** `ADD` okur, `PUSH 3` EX'te yazar → `pc_en=0, ifid_en=0, idex_flush=1` → `S_STALL` |
| 5 | `HALT` | `ADD` | *(bubble)* | `PUSH 3` | `PUSH 3` WB'de (write-through: `TOS=3, NOS=5`), `ADD` doğru veriyi okur → `S_RUN` |
| 6 | — | `HALT` | `ADD` | *(bubble)* | `HALT` algılandı → `S_DRAIN` |
| 7 | — | — | *(bubble)* | `ADD` | `ADD` sonucu `8` yığına yazılır (`S_DRAIN`) |
| 8 | — | — | — | *(bubble)* | Boru hattı boş → `S_HALTED` (`halted = 1`) |

---

### 8.2 Kontrol Çakışması (Control Hazard) ve Dallanma Cezası (Neden 2 Çevrim?)
`JMP` ve `JZ` komutlarının dallanma kararı (`branch_taken`) **EX aşamasında** `branch_unit.v` tarafından verilir (`JZ` için `TOS == 0` kontrolü gerekir).
Dallanma `EX`'te alındığı anda:
1. Yanlış yoldaki 1. komut (`PC + 1`) çoktan `ID` aşamasındadır.
2. Yanlış yoldaki 2. komut (`PC + 2`) o çevrimde `IF` aşamasında çekilmektedir.

Bu iki yanlış yol komutunun yığını bozmaması için aynı çevrimde (Karar #1, Mealy çıkışı):
- `pc_en = 1`, `pc_load = 1` → `PC` doğrudan hedef adrese (`branch_addr`) yüklenir.
- `ifid_flush = 1` → `IF`'teki yanlış yol komutu balona dönüştürülür.
- `idex_flush = 1` → `ID`'deki yanlış yol komutu balona dönüştürülür.
- `exwb_flush = 0` → **`JZ` komutunun kendisi `EX`'ten `WB`'ye geçip `TOS`'u pop edebilmelidir!**

Sonuç: İki yanlış yol komutu atıldığı için **alınan her dallanmanın cezası tam 2 çevrimdir.** Alınmayan `JZ` komutunda flush yapılmaz (0 çevrim dallanma cezası).

---

## Bölüm 9: Kontrol Birimi ve 7 Durumlu FSM

### 9.1 Neden FSM Kullanıldı?
Sadece kombinasyonel bir kontrol birimi tek çevrimlik kararları verebilir; ancak boru hatlı bir işlemcide **zamana yayılan ve kalıcı (sticky) durumlar** vardır:
1. `HALT` geldiğinde işlemci hemen duramaz; `EX` ve `WB`'deki eski komutların bitmesini beklemelidir (`S_DRAIN → S_HALTED`).
2. `ERROR` (taşma, boş yığın, geçersiz opcode) oluştuğunda `PC` ve yığın **reset gelene kadar kalıcı olarak dondurulmalıdır** (`S_ERROR`).
3. `S_RESET`, `S_STALL`, `S_FLUSH` durumları hem boru hattı yaşam döngüsünü netleştirir hem de dalga formlarında/testlerde hata ayıklamayı kolaylaştırır.
4. **Mealy + Moore Hibrit Yapı (Karar #1):** `S_STALL` ve `S_FLUSH` durum geçişlerini izlemek için tutulur, ancak `branch_taken` ve `hazard` sinyalleri **aynı çevrimde** (Mealy) `flush`/`stall` üretir. Böylece yanlış yol komutu asla `EX/WB`'ye kaçamaz.

### 9.2 FSM Durum Diyagramı (Mermaid)

```mermaid
stateDiagram-v2
    [*] --> S_RESET : rst = 1
    S_RESET --> S_RUN : 1 çevrim (otomatik)

    S_RUN --> S_ERROR : error_event (Öncelik 1)
    S_RUN --> S_FLUSH : branch_taken (Öncelik 2)
    S_RUN --> S_STALL : hazard (Öncelik 3)
    S_RUN --> S_DRAIN : HALT & !pipe_empty (Öncelik 4)
    S_RUN --> S_HALTED : HALT & pipe_empty (Öncelik 4)
    S_RUN --> S_RUN : normal akış

    S_STALL --> S_ERROR : error_event
    S_STALL --> S_FLUSH : branch_taken
    S_STALL --> S_STALL : hazard
    S_STALL --> S_RUN : hazard bitti

    S_FLUSH --> S_ERROR : error_event
    S_FLUSH --> S_FLUSH : branch_taken
    S_FLUSH --> S_RUN : normal akış

    S_DRAIN --> S_ERROR : wb_error (Öncelik 1)
    S_DRAIN --> S_FLUSH : branch_taken (Karar #2)
    S_DRAIN --> S_HALTED : pipe_empty (!ex_valid & !wb_valid)
    S_DRAIN --> S_DRAIN : draining

    S_HALTED --> S_HALTED : rst = 0 (kalıcı)
    S_HALTED --> S_RESET : rst = 1

    S_ERROR --> S_ERROR : rst = 0 (kalıcı)
    S_ERROR --> S_RESET : rst = 1
```

### 9.3 Öncelik Sırası ve Çıkış Tablosu
**Öncelik:** `error > branch_taken > hazard > HALT`
- **Karar #2:** `S_DRAIN` içindeyken eski bir `JZ`/`JMP` `EX`'te alınırsa `branch_taken` kazanır → `HALT` yanlış yoldaydı → flush + `S_FLUSH → S_RUN`.
- **Karar #4:** `branch_taken = 1` iken `ID`'deki yanlış yol komutunun ürettiği `illegal/underflow/overflow` hataları bastırılır (`id_error = !branch_taken && (...)`). `WB`'deki eski komutun hatası (`wb_error`) bastırılmaz.

| Durum / Olay | `pc_en` | `pc_load` | `ifid_en` | `ifid_flush` | `idex_flush` | `exwb_flush` | `stack_freeze` | `halted` | `error` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| `S_RESET` | 0 | 0 | 0 | 1 | 1 | 1 | 0 | 0 | 0 |
| Normal (`S_RUN`) | 1 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 |
| Hazard (Mealy → `S_STALL`) | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| Branch (Mealy → `S_FLUSH`) | 1 | 1 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| HALT / `S_DRAIN` | 0 | 0 | 0 | 1 | 1 | 0 | 0 | 0 | 0 |
| `S_HALTED` | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| Error / `S_ERROR` | 0 | 0 | 0 | 1 | 1 | 1 | 1 | 0 | 1 |

### 9.4 Komut Çözücü (Decoder) Tablosu (Zorunlu 10 Komut)

| Komut | Opcode | `alu_op` | `stack_op` | `uses_stack` | `writes_stack` | `is_branch` | `min_depth` | `illegal` |
|---|---|---|---|---:|---:|---:|---:|---:|
| `NOP` | `0x0` | `ALU_ADD` | `STACK_NONE` | 0 | 0 | 0 | 0 | 0 |
| `PUSH` | `0x1` | `ALU_PASS_IMM` | `STACK_PUSH` | 0 | 1 | 0 | 0 | 0 |
| `POP` | `0x2` | `ALU_ADD` | `STACK_POP1` | 0 | 1 | 0 | 1 | 0 |
| `ADD` | `0x3` | `ALU_ADD` | `STACK_REPLACE2` | 1 | 1 | 0 | 2 | 0 |
| `SUB` | `0x4` | `ALU_SUB` | `STACK_REPLACE2` | 1 | 1 | 0 | 2 | 0 |
| `AND` | `0x5` | `ALU_AND` | `STACK_REPLACE2` | 1 | 1 | 0 | 2 | 0 |
| `OR` | `0x6` | `ALU_OR` | `STACK_REPLACE2` | 1 | 1 | 0 | 2 | 0 |
| `JMP` | `0x9` | `ALU_ADD` | `STACK_NONE` | 0 | 0 | 1 (`is_jmp`) | 0 | 0 |
| `JZ` | `0xA` | `ALU_ADD` | `STACK_POP1` | 1 | 1 | 1 (`is_jz`) | 1 | 0 |
| `HALT` | `0xF` | `ALU_ADD` | `STACK_NONE` | 0 | 0 | 0 (`is_halt`) | 0 | 0 |
| Diğer (`0x7, 0x8, 0xB..0xE`) | — | `ALU_ADD` | `STACK_NONE` | 0 | 0 | 0 | 0 | **1 → ERROR** |

---

## Sunum ve Savunma Soruları (Hızlı Cevap Rehberi)

1. **"Neden FSM kullandınız, sadece kombinasyonel kontrol yetmez miydi?"**
   - `HALT` sonrası `EX` ve `WB` aşamalarının boşaltılması (`S_DRAIN → S_HALTED`) ve `ERROR` durumunun reset gelene kadar kalıcı (`sticky`) kalarak `PC` ve yığını dondurması bellekli (durumlu) bir kontrol gerektirir. Ayrıca `S_STALL` ve `S_FLUSH` durumları dalga formunda boru hattı davranışını gözlemlemeyi sağlar.
2. **"Dallanma cezası neden 2 çevrim?"**
   - `JMP`/`JZ` kararı `EX` aşamasında netleşir. O anda `ID`'de 1, `IF`'te 1 olmak üzere yanlış yoldan 2 komut boru hattına girmiştir. İkisi de `ifid_flush` ve `idex_flush` ile aynı çevrimde balona çevrilir → 2 çevrim ceza.
3. **"Neden `PUSH + ADD` 2 değil de tam 1 çevrim stall üretiyor?"**
   - Yığın (`hardware_stack.v`) write-through özelliklidir. `PUSH` `WB` aşamasına geçtiği anda yeni `TOS`/`NOS` kombinasyonel olarak `ID`'ye yansır. Bu yüzden yalnızca `EX → ID` çakışması için 1 çevrim stall yeterlidir.
4. **"`branch_taken = 1` iken neden `exwb_flush = 0`?"**
   - Çünkü `JZ` komutunun kendisi o çevrimde `EX`'tedir ve `TOS`'u pop edebilmesi için `WB`'ye ilerlemesi gerekir. Yalnızca `IF` ve `ID`'deki yanlış yol komutları flush edilir.
5. **"HALT `ID`'deyken önündeki `JZ` alınırsa ne olur?" (Karar #2)**
   - `branch_taken` önceliklidir. `S_DRAIN`'de bile `branch_taken = 1` gelirse `HALT`'ın yanlış yolda olduğu anlaşılır; flush yapılır ve `S_FLUSH → S_RUN`'a dönülür.
6. **"Yanlış yoldaki komut boş yığında `ADD` olursa işlemci `ERROR`'a girer mi?" (Karar #4)**
   - Hayır. `branch_taken = 1` iken `ID`'deki komut yanlış yoldadır ve flush edilecektir; bu nedenle `ID` kaynaklı hatalar (`illegal`, `underflow`, `overflow`) bastırılır.
