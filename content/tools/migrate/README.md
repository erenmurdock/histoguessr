# content/tools/migrate – dev'den canlıya içerik taşıma (A10.3d)

Adım adım işletim: `docs/ops/a10_3d_icerik_tasima.md`. Kısaca: dev SQL Editor'de `sql/a10_3d_dev_export.sql` → CSV `content/_local/out/a10_3d_export.csv` → `build_import.py` → `r2_copy.py` (kuru → `--copy` → kuru) → canlıda `a10_3d_import.sql` → `sql/a10_3d_prod_verify.sql` + `r2_copy.py --verify`.

| Dosya | Görev |
|---|---|
| `build_import.py` | Dışa aktarmayı doğrular. `content/_local/out/`'a `a10_3d_import.sql` (GİZLİ, tek işlem), `a10_3d_keys.txt` ve `a10_3d_rollback.sql` yazar. Ekrana yalnız sayı basar. Yalnız stdlib. |
| `r2_copy.py` | `full/` + `thumb/` nesnelerini dev bucket'ından canlıya kopyalar. Kuru çalışma varsayılandır. Üzerine yazmaz (`If-None-Match: *`) ve SHA-256 ile doğrular. `--verify` canlıda varlığı ve başlıkları denetler. Kimlik bilgileri yalnız ortam değişkenlerinden: `R2_ACCOUNT_ID`, `SRC_R2_*`, `DST_R2_*`. |
| `sql/*.sql` | Salt-okur sorgular. Dev: sayım + dışa aktarma. Canlı: doğrulama + anahtar listesi. |

Testler (ağsız, sahte veri ve sahte S3 istemcisi):

```powershell
cd content\tools\migrate; ..\..\..\.venv\Scripts\python -m unittest -v
```

Gizli veriler (dışa aktarma ve içe aktarma SQL'i) yalnız git dışındaki `content/_local/` altında durur. `build_import.py` çıktı klasörü başka bir yerdeyse çalışmaz.
