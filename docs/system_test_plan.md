# Sistem Test Hazırlığı

## Örnek program

`PUSH 5, PUSH 3, ADD, PUSH 2, SUB, HALT`:

```text
1005
1003
3000
1002
4000
F000
```

Bu program `prog/sample_5_3.hex` dosyasıyla eşleşir.

## Beklenen stack sonucu

1. PUSH 5: stack derinliği 1, TOS = 5
2. PUSH 3: stack derinliği 2, TOS = 3, NOS = 5
3. ADD: TOS/NOS = 8, stack derinliği 1
4. PUSH 2: stack derinliği 2, TOS = 2, NOS = 8
5. SUB: NOS - TOS = 8 - 2 = 6, stack derinliği 1
6. HALT: işlem durur

Beklenen TOS: `16'h0006`, beklenen derinlik: `5'd1`.

## Mevcut çalışma durumu

Gerçek `control_unit.v` Member B tarafından henüz yüklenmediği için bu program tam sistem testi olarak çalıştırılamaz. Mevcut `stubs/control_unit_stub.v` geçici bağlantı modülüdür; resmi FSM, hazard ve stall davranışını kanıtlamaz.

## B modülü geldikten sonraki test bağlantısı

1. Gerçek `control_unit.v` B'nin branch'inden Yerel Member A çalışma ağacına teslim edilecek.
2. `top_stack_cpu.v` içindeki `control_unit` instance'ı stub yerine gerçek modülün portlarıyla derlenecek.
3. `Makefile` `tb_system*` testini C/D modülleriyle birlikte derleyecek.
4. Test `halted==1`, `error==0`, `stack_top==0006`, `depth==1` kontrolünü yapacak.
5. `cycle_count` ve `retired_count` çıktıları tutulacak ve CPI hesaplaması için kullanılabilecek.

Bu belge şu anda bir çalıştırma bildirimi değildir; gerçek test sonucu yalnızca Member B modülü ve C/D yerel dosyaları mevcutken elde edilir.
