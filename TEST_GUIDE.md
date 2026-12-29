# Inception: Kolay Test Rehberi

Docker ve FileZilla kurulu, proje `~/inception` klasörüne klonlanmış olmalı.

Aşağıda **`zkayadib`** yazan her yere kendi 42 login'ini yaz.

---

## 1. Kurulum

```bash
cd ~/inception
make setup LOGIN=zkayadib
echo "127.0.0.1 zkayadib.42.fr" | sudo tee -a /etc/hosts
make
```

`make` birkaç dakika sürer. Hata vermeden bitmesi yeterli.

---

## 2. Çalışıyor mu?

```bash
make ps
```

✅ 3 satır görmelisin: `mariadb`, `nginx`, `wordpress`. Hepsi **Up**, mariadb ve wordpress **(healthy)**.

---

## 3. Siteyi aç

Tarayıcıda: **https://zkayadib.42.fr**

- "Güvenli değil" uyarısı çıkar → **Gelişmiş → Devam et**. (Sertifikayı kendimiz imzaladık, bu normal.)
- ✅ WordPress sitesi açılmalı, kurulum sayfası **çıkmamalı**.

**http://zkayadib.42.fr** (s'siz) ise ❌ **açılmamalı**. Tarayıcı kendiliğinden https'e geçebilir; emin olmak için:

```bash
curl -I http://zkayadib.42.fr
```

✅ `Connection refused` görmelisin.

---

## 4. WordPress'e gir

Şifreler:

```bash
cat secrets/credentials.txt
```

- `WP_ADMIN_PASSWORD` → yönetici (kullanıcı adı: login'in)
- `WP_USER_PASSWORD` → yazar (kullanıcı adı: `editor42`)

Giriş adresi: **https://zkayadib.42.fr/wp-login.php**

**Yorum yaz:**
1. `editor42` ile gir.
2. Siteye dön, "Hello world!" yazısını aç, bir yorum yaz.
3. Yorum "onay bekliyor" diyebilir, bu normal.
4. Çıkış yap, **yönetici** ile gir → **Comments** → yorumu **Approve** et.
5. ✅ Yorum sitede görünüyor.

**Sayfa düzenle:**
1. Yönetici ile → **Pages → Sample Page → Edit**.
2. Bir cümle değiştir → **Save**.
3. ✅ Sayfayı sitede aç, değişiklik görünüyor.

---

## 5. Veritabanına gir

Root şifresini kopyala:

```bash
cat secrets/db_root_password.txt
```

Gir (şifreyi yapıştır, ekranda görünmez, Enter'a bas):

```bash
docker exec -it mariadb mariadb -u root -p
```

İçeride sırayla:

```sql
SHOW DATABASES;
USE wordpress;
SHOW TABLES;
SELECT user_login FROM wp_users;
EXIT;
```

✅ `wordpress` veritabanı var, tablolar dolu, 2 kullanıcı görünüyor.

---

## 6. Ağ ve volume'lar

```bash
docker network ls
docker volume ls
docker volume inspect wordpress | grep device
docker volume inspect mariadb | grep device
```

✅ `inception` ağı var.
✅ `device` satırlarında `/home/zkayadib/data/...` yazıyor.

---

## 7. Çökme testi

MariaDB'yi çökert:

```bash
docker exec mariadb sh -c 'kill 1'
```

10 saniye bekle, sonra:

```bash
make ps
```

✅ mariadb kendiliğinden yeniden **Up** olmuş. Site hâlâ açılıyor.

---

## 8. Yeniden başlatma testi

```bash
sudo reboot
```

VM açılınca:

```bash
cd ~/inception
make
```

✅ Site açılıyor, **yazdığın yorum ve sayfa değişikliği hâlâ duruyor**.

---

## 9. Port değiştirme (değerlendirmede istenecek)

En sık istenen: siteyi 443 yerine **8443** portundan açmak.

**1)** Dosyayı aç:

```bash
nano srcs/docker-compose.yml
```

`"443:443"` satırını bul, **`"8443:443"`** yap. Kaydet: `Ctrl+O`, `Enter`, `Ctrl+X`.

**2)** Yeniden başlat ve WordPress'e yeni adresi söyle:

```bash
make down && make
docker exec wordpress wp option update home https://zkayadib.42.fr:8443 --allow-root
docker exec wordpress wp option update siteurl https://zkayadib.42.fr:8443 --allow-root
```

✅ Tarayıcıda **https://zkayadib.42.fr:8443** açılıyor.

**3)** Geri al:

```bash
docker exec wordpress wp option update home https://zkayadib.42.fr --allow-root
docker exec wordpress wp option update siteurl https://zkayadib.42.fr --allow-root
git checkout -- srcs/docker-compose.yml
make down && make
```

> Başka bir port istenirse hangi dosyaların değişeceği `DEV_DOC.md` içindeki tabloda yazıyor.

---

## 10. Bonus

```bash
make bonus
make ps
```

✅ 8 satır: `adminer`, `backup`, `ftp`, `mariadb`, `nginx`, `redis`, `website`, `wordpress`.

**CV sitesi:** Tarayıcıda **https://zkayadib.42.fr/site/** → ✅ CV sayfası açılıyor.

**Adminer:** Tarayıcıda **https://zkayadib.42.fr/adminer/**

| Alan | Ne yazacaksın |
|---|---|
| System | MySQL / MariaDB |
| Server | `mariadb` |
| Username | `wpuser` |
| Password | `cat secrets/db_password.txt` çıktısı |
| Database | `wordpress` |

✅ Giriş yapınca tablolar görünüyor.

**FTP (FileZilla):**

Şifre: `cat secrets/ftp_password.txt`

| Alan | Ne yazacaksın |
|---|---|
| Host | `zkayadib.42.fr` |
| Username | `ftp42` |
| Password | yukarıdaki şifre |
| Port | `21` |

**Quickconnect**'e bas. Şifreleme uyarısı çıkarsa düz FTP'yi kabul et.
✅ Sağ tarafta WordPress dosyaları (`wp-config.php`, `wp-content` ...) görünüyor.
✅ Bir dosyayı sağa sürükle → yükleniyor.

**Redis:**

```bash
docker exec wordpress wp redis status --allow-root | grep Status
```

✅ `Status: Connected`

**Backup:**

```bash
docker exec backup backup.sh
sudo ls /home/zkayadib/data/backup
```

✅ `wordpress_<tarih>.sql.gz` dosyası oluştu.

---

## 11. Bitirince

```bash
make down      # durdurur, veriler kalır
make fclean    # her şeyi siler, veriler dahil
```

---

## Bir şey ters giderse

| Ne oldu | Ne yap |
|---|---|
| `missing secrets/...` | `make setup LOGIN=zkayadib` |
| Site hiç açılmıyor | `/etc/hosts` satırını ekledin mi? `grep 42.fr /etc/hosts` |
| `502 Bad Gateway` | Biraz bekle, olmazsa `make down && make` |
| Konteyner sürekli yeniden başlıyor | `docker logs <adı>` ile hatayı oku |
| Hiçbir şey çalışmıyor | `make fclean`, sonra `make` |
