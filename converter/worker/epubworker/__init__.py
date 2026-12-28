"""PDF → EPUB 3 işçisi. Node servisi `python -m epubworker` ile çağırır."""

# Sayfa önbelleğinin sürümü; sayfa çıktısını değiştiren her düzeltmede artar.
PIPELINE_VERSION = 1


class UserError(Exception):
    """Kullanıcıya olduğu gibi gösterilebilecek Türkçe hata."""
