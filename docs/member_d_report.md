# Üye D Tasarım Raporu (Bölüm 11)

## 1. Genel kapsam ve sorumluluk
Proje, 16-bit 4 aşamalı boru hatlı (IF-ID-EX-WB) bir yığın işlemcisidir. Member D sorumluluğu; aritmetik mantık birimi (`alu.v`), IF/ID ve EX immediate/patch tanımları, `tb_alu` ve sistem seviyesi testler, dalga formu ekran görüntüleri ve CPI/performans analizidir.

## 2. ALU ve yardımcı tanımlar
- `rtl/alu.v` modülü `ADD`, `SUB`, `AND`, `OR`, `PASS_IMM`, sıfır bayrağı ve dallanma/karşılaştırma çıkışlarını üretir.
- Ortak sabitler ve entegrasyon yaması `defs_alu_patch.vh` ile sağlanmıştır (`ALU_ADD`, `ALU_SUB`, `ALU_AND`, `ALU_OR`, `ALU_PASS_IMM`, `OP_JMP`, `OP_JZ` ve `` `ifndef `` guard'ları).
- İlgili değişiklikler `feature/member-...` dalında `silasudebayram` commit'iyle (*"Add ALU, IF/ID and unit tests"*) repoya girmiş ve `develop` dalında birleştirilmiştir.
- IF/ID yazmacı ve EX aşaması immediate mux bağlantıları entegrasyon akışında teyit edilmiştir.

## 3. Entegrasyon ve dal durumu
- Kod entegrasyonu `develop` dalı üzerinden doğrulanmıştır.
- `member_d` raporu ve görselleri `docs/` altında ayrı dosyalar halinde tutulur (`member_d_report.md`, `u_fpush.png`, `cpi.png`).

## 4. Dalga formları ve CPI analizi

| Test Senaryosu | Durum | `top` | `depth` | `stalls` | `error` | `cycles` | `retired` | CPI (`cycles / retired`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `sample_5_3` | PASS | 6 | 1 | - | - | 12 | 5 | 2.40 |
| `push4` | PASS | 4 | 4 | 0 | - | 9 | 4 | 2.25 |
| `push_add` | PASS | 8 | 1 | 1 | - | 9 | 3 | 3.00 |
| `jz_taken` | PASS | 1 | 1 | - | - | 11 | 3 | 3.67 |
| `jz_not_taken` | PASS | 7 | 1 | - | - | 9 | 3 | 3.00 |
| `empty_add` | PASS (err) | - | 0 | - | 1 | 2 | 0 | N/A |
| `full_push` | PASS (err) | - | 15 | - | 1 | 18 | 0 | N/A |

- **Komut tamamlayan (PASS) 5 senaryo toplamı:** 50 çevrim, 18 komut → ortalama CPI = **2.78** (`50 / 18`)
- **Tüm senaryolar (hata dahil) toplamı:** 70 çevrim, 18 komut → genel oran = **3.89** (`70 / 18`)
- **Simülasyon süresi:** `$finish` at `416000` (`1ps`), VCD çıktısı: `tb_system_all.vcd`
-

## 5. Test ve teslim durumu
- `tb_alu` birim testleri ve sistem seviyesi testbench (`tb_system_all`) çalıştırılmıştır.
- Doğrulanan başlıca akışlar:
  - Aritmetik/mantıksal işlemler ve sıfır bayrağı
  - `PASS_IMM` ve dallanma (`JMP` / `JZ`) senaryoları
  - Entegre sistem/yığın testleri
- Çapraz kod incelemesi (`D -> A`) Üye A'nın modülleri (`pc_unit.v`, `instruction_memory.v`, `top_stack_cpu.v`) üzerinden tamamlanmıştır.
- Eksik/sınırlı noktalar: Ayrı ek GTKWave `.vcd` karesi yerine mevcut `u_*.png` ve `cpi.png` çıktıları kullanılmıştır; sayısal CPI değerleri özet dosyalardan teyit edilmelidir.
-VARSA_BURAYA_YAZ]`
