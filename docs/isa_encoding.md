# ISA Kodlama Tablosu

Bu tablo, `rtl/defs.vh` ve mevcut örnek HEX dosyalarından çıkarılmıştır.
Resmî tasarım raporu çalışma ağacında bulunmadığı için rapordaki ek bölüm bilgisi karşılaştırılamamıştır.

## Komut formatı

16-bit komut: `[15:12] opcode`, `[11:8] ayrılmış`, `[7:0] operand/immediate`

## Kodlama tablosu

| Komut | Opcode | [11:8] | [7:0] | İşlev | Durum |
|---|---:|---|---|---|---|
| NOP | 0 | 0000 | 00-FF belirsiz | Yığın veya PC dışında işlem yok | Tanımlı |
| PUSH | 1 | 0000 beklenir | 8-bit işaretsiz kaynak, ALU'da 16-bit'e işaret genişletilir | Yığının tepesine değer ekler | Tanımlı |
| POP | 2 | 0000 beklenir | Ayrılmış | TOS öğesini çıkarır | Tanımlı |
| ADD | 3 | 0000 beklenir | Ayrılmış | NOS + TOS | Tanımlı |
| SUB | 4 | 0000 beklenir | Ayrılmış | NOS - TOS | Tanımlı |
| AND | 5 | 0000 beklenir | Ayrılmış | NOS & TOS | Tanımlı |
| OR | 6 | 0000 beklenir | Ayrılmış | NOS OR TOS | Tanımlı |
| DUP | 7 | Belirsiz | Belirsiz | Bonus/TBD | Tanımlı opcode, davranış uygulama dışında |
| SWAP | 8 | Belirsiz | Belirsiz | Bonus/TBD | Tanımlı opcode, davranış uygulama dışında |
| JMP | 9 | 0000 beklenir | 8-bit dal adresi | PC'yi adreslenmiş hedefe yükler | Tanımlı |
| JZ | A | 0000 beklenir | 8-bit dal adresi | TOS sıfırsa PC'yi hedefe yükler | Tanımlı |
| B-E | B-E | Tanımsız | Tanımsız | Tanımsız opcode aralığı | ERROR |
| HALT | F | 0000 beklenir | Ayrılmış | Çalışmayı durdurur | Tanımlı |

## Gözlemler

- Veri genişliği 16 bit; PC genişliği 8 bit; stack derinliği 16.'dir.
- PUSH immediate alanı `1005`, `1003` biçimindeki HEX örneklerinde `[7:0]` alanındadır.
- JMP/JZ hedefi 8-bit `[7:0]` alanındadır.
- DUP ve SWAP için operand biçimi mevcut kaynaklarda açıkça tanımlanmamıştır; bonus özellik olarak bırakılmıştır.
- B-E aralığı opcode olarak tanımlı değildir ve hata olarak ele alınmalıdır.
