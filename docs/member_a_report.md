# Üye A Tasarım Raporu 1–5

## 1. Genel mimari ve kapsam

Proje, 16-bit 4 aşamalı boru hatlı (IF-ID-EX-WB) bir yığın işlemcisidir. Member A sorumluluğu; PC birimi, komut belleği, top-level entegrasyon, PC/IMEM testleri, örnek programlar ve ISA belgesidir.

Mevcut sistem 256 girişli 16-bit ROM'dan komut okur. PC 8-bit'tir. Yığın 16 derinliklidir ve veri yolu 16-bit'tir.

Çalışma ağacında resmî tasarım raporu bulunmadığı için bölüm adları resmî dosyayla karşılaştırılmamıştır. Aşağıdaki başlıklar görev dağılımındaki 1–5 numaralı kapsamı temsil eder.

## 2. PC birimi ve komut belleği

`rtl/pc_unit.v` senkron reset, PC artırma ve dal yükleme önceliğini uygular:

1. Reset: PC = 0
2. PC load: PC = branch_addr
3. PC enable: PC = PC + 1
4. Aksi halde PC tutulur

`rtl/instruction_memory.v` 256x16 ROM oluşturur. Başlangıçta tüm adresler NOP'dur ve `sample_5_3.hex` dosyası `$readmemh` ile yüklenir.

## 3. Top-level entegrasyon

`rtl/top_stack_cpu.v` aşağıdaki akışı bağlar:

- PC ve instruction memory: IF
- IF/ID register: instruction ve valid taşıma
- EX decode ve stack/ALU alanları
- ALU ve branch unit
- Üye C'nin `wb_stage.v` üzerinden EX/WB register ve hardware stack
- Mevcut Member B stub'u kontrol sinyalleri için

Geçerli bağlantılarda `wb_stage.v` tek WB çözümü olarak kullanılır. Mevcut top-level içindeki ayrı inline WB registeri kaldırılmıştır.

## 4. Pipeline ve branch davranışı

IF/ID register'i flush önceliğiyle bubble üretir. EX registeri valid=0 ve stack_op=NONE değeriyle flush/bubble davranır.

Branch Unit'ın `branch_taken` ve `branch_addr` sinyalleri top-level effective PC load yolu ile PC birimine ve IF/ID flush yoluna bağlanmıştır.

ALU zero sinyali mevcut top-levelde kullanılmamaktadır; JZ kararı Üye D'nin `branch_unit.v` modülü tarafından TOS üzerinden yapılmaktadır.

## 5. Test ve teslim durumu

`tb/tb_pc_imem.v` Icarus Verilog ile çalıştırılmış ve `ALL PASS` vermiştir.

Çalıştırılan test:

- Reset
- PC artışı
- PC stall
- branch PC yükleme
- reset tekrar testi
- boş ROM adresinin NOP olması

Gerçekleşen sonuç: `make test` ile `1/1 PASS`.

Gerçek Member B control unit'i henüz mevcut olmadığı için bütünleşik sistem testi çalıştırılamamıştır. Geçici stub gerçek kontrol FSM'i temsil etmez ve sistem teslim kanıtı olarak kullanılmamalıdır.
