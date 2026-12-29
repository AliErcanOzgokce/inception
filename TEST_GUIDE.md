# Inception: Sıfırdan Test Rehberi

Bu rehber, değerlendirme sayfasındaki (evaluation sheet) bütün adımları temiz bir
Debian VM'de sırayla denemen içindir. Her adımda **beklenen sonuç** yazıyor;
hepsi tutuyorsa projen değerlendirmeye hazırdır.

> Komutların hepsi **VM içinde** çalıştırılır. Tarayıcı adımlarını VM'deki
> tarayıcıdan yap. `curl` ile yapılan kontroller tarayıcı açmadan da görmeni sağlar.

---

## 0. Başlamadan: login değişkeni

Bütün komutlar bu iki değişkeni kullanıyor. Her yeni terminalde önce bunu çalıştır
(`zkayadib` yerine kendi 42 login'ini yaz):

```bash
L=zkayadib
D=$L.42.fr
```

---

## 1. VM ve Docker kurulumu (bir kez)

Debian 13 (trixie) VM içinde:

```bash
sudo apt-get update
sudo apt-get install -y ca-certificates curl git make openssl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list
sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker $USER
```

Oturumu kapatıp aç (ya da `newgrp docker`), sonra kontrol et:

```bash
docker compose version     # v2.20 veya üstü olmalı
docker run --rm hello-world
```

---

## 2. Ön hazırlık: değerlendirmedeki temizlik komutu

Değerlendirici önce her şeyi siler. Aynısını yap:

```bash
docker stop $(docker ps -qa); docker rm $(docker ps -qa); docker rmi -f $(docker images -qa); docker volume rm $(docker volume ls -q); docker network rm $(docker network ls -q) 2>/dev/null
sudo rm -rf /home/$L/data/*
```

Sonra repoyu **boş bir klasöre** klonla:

```bash
rm -rf ~/eval && mkdir ~/eval && cd ~/eval
git clone https://github.com/AliErcanOzgokce/inception.git
cd inception
ls -A
```

**Beklenen:** `Makefile`, `srcs/`, `secrets/`, `README.md`, `USER_DOC.md`, `DEV_DOC.md` var.

Şifre dosyalarını ve `.env`'yi oluştur, alan adını ekle:

```bash
make setup LOGIN=$L
grep -q "$D" /etc/hosts || echo "127.0.0.1 $D" | sudo tee -a /etc/hosts
```

**Beklenen:** `srcs/.env` ve `secrets/*.txt` oluştu. `grep LOGIN srcs/.env` login'ini gösteriyor.

---

## 3. Genel talimatlar: okunarak yapılan kontroller

Her satırın çıktısı **boş** olmalı (yani hiçbir şey bulunamamalı):

```bash
grep -nE 'network(_mode)?: *host|links:' srcs/docker-compose.yml
grep -rn -- '--link' Makefile srcs
grep -rnE 'tail -f|sleep infinity|while true' Makefile srcs
grep -rn 'ENTRYPOINT.*&' srcs
grep -rh '^FROM' srcs --include=Dockerfile | grep -v 'debian:bookworm'
git ls-files | grep -E 'secrets/.+\.txt|srcs/\.env$'
```

Bunlar ise **bir şey göstermeli**:

```bash
grep -n '^networks:' srcs/docker-compose.yml   # networks tanımı var
head -1 README.md                              # *This project has been created ... by <login>.*
grep '^## ' README.md                          # Description, Instructions, Resources
wc -l USER_DOC.md DEV_DOC.md                   # ikisi de dolu
```

---

## 4. Makefile'ı çalıştır

```bash
make
```

**Beklenen:** Birkaç dakika sürer, hata vermeden biter.

---

## 5. Docker temelleri, ağ ve volume'lar

```bash
cd srcs && docker compose ps && cd ..
docker images
docker network ls
docker volume ls
docker volume inspect wordpress | grep device
docker volume inspect mariadb   | grep device
```

**Beklenen:**
- 3 konteyner `Up`; mariadb ve wordpress `(healthy)`.
- `IMAGE` sütunu `nginx:inception`, `wordpress:inception`, `mariadb:inception` gösteriyor; **`sha256:...` görünmüyor**.
- `inception` ağı listede.
- `device` satırı `/home/<login>/data/wordpress` ve `/home/<login>/data/mariadb`.

Named volume olduğunu göster:

```bash
docker inspect -f '{{range .Mounts}}{{.Type}} {{.Destination}}{{println}}{{end}}' wordpress
```

**Beklenen:** `volume /var/www/html`

---

## 6. NGINX ve TLS

```bash
curl -m 5 -I http://$D            # HTTP kapalı olmalı
curl -kI https://$D               # HTTPS açık olmalı
```

**Beklenen:** İlki `Connection refused` ya da zaman aşımı. İkincisi `HTTP/1.1 200 OK`.

```bash
echo | openssl s_client -connect $D:443 -tls1_2 2>/dev/null | grep "New,"
echo | openssl s_client -connect $D:443 -tls1_3 2>/dev/null | grep "New,"
echo | openssl s_client -connect $D:443 -tls1_1 -cipher 'DEFAULT@SECLEVEL=0' 2>&1 | grep -i alert
```

**Beklenen:** TLSv1.2 ve TLSv1.3 bağlanıyor, TLSv1.1 `alert protocol version` ile reddediliyor.

```bash
docker ps --format '{{.Names}} {{.Ports}}'
```

**Beklenen:** Dışarıya açık (`0.0.0.0:...->`) tek port `443`.

**Tarayıcıda:** `https://<login>.42.fr` aç, sertifika uyarısını kabul et. WordPress sitesi
açılmalı, **kurulum sayfası görünmemeli**.

---

## 7. WordPress

Kullanıcılar ve şifreler:

```bash
docker exec wordpress wp user list --allow-root --fields=user_login,roles
cat secrets/credentials.txt
```

**Beklenen:** İki kullanıcı: login'in (`administrator`) ve `editor42` (`author`).
Yönetici adında `admin` geçmiyor.

**Tarayıcıda yorum ekle:**
1. `https://<login>.42.fr/wp-login.php` → `editor42` ve `WP_USER_PASSWORD` ile gir.
2. "Hello world!" yazısını aç, yorum yaz, gönder.
3. Yorum onay bekleyebilir (normal). Yönetici olarak gir → **Comments** → onayla.

**Tarayıcıda sayfa düzenle:**
1. Yönetici olarak gir → **Pages** → **Sample Page** → **Edit**.
2. Metni değiştir → **Save/Update** → sayfayı sitede aç, değişikliği gör.

Tarayıcısız alternatif (aynı sonucu verir):

```bash
docker exec wordpress wp comment create --comment_post_ID=1 --comment_content="test yorumu" --user=editor42 --comment_approved=1 --allow-root
curl -sk "https://$D/?p=1" | grep "test yorumu"

P=$(docker exec wordpress wp post list --post_type=page --name=sample-page --field=ID --allow-root)
docker exec wordpress wp post update $P --post_content="Sayfa duzenlendi" --allow-root
curl -sk "https://$D/?page_id=$P" | grep "Sayfa duzenlendi"
```

Dockerfile'larda nginx olmadığını göster:

```bash
grep -i nginx srcs/requirements/wordpress/Dockerfile srcs/requirements/mariadb/Dockerfile
```

**Beklenen:** Çıktı boş.

---

## 8. MariaDB

```bash
cat secrets/db_root_password.txt
docker exec -it mariadb mariadb -u root -p
```

Şifreyi yapıştır, sonra:

```sql
SHOW DATABASES;
USE wordpress;
SHOW TABLES;
SELECT user_login FROM wp_users;
SELECT comment_author, comment_content FROM wp_comments;
EXIT;
```

**Beklenen:** `wordpress` veritabanı dolu; iki kullanıcı ve eklediğin yorum görünüyor.

```bash
docker exec mariadb mariadb -u root -e 'SELECT 1'            # şifresiz: reddedilmeli
timeout 3 bash -c '</dev/tcp/127.0.0.1/3306' && echo ACIK || echo KAPALI
```

**Beklenen:** İlki `Access denied`. İkincisi `KAPALI` (3306 dışarıya açık değil).

---

## 9. PID 1 ve çökme sonrası yeniden başlama

```bash
for c in nginx wordpress mariadb; do echo "$c: $(docker exec $c cat /proc/1/comm)"; done
```

**Beklenen:** `nginx`, `php-fpm8.2`, `mariadbd` (bash, sleep, tail değil).

```bash
docker exec mariadb sh -c 'kill 1'
sleep 10
docker inspect -f '{{.RestartCount}} {{.State.Status}}' mariadb
curl -skI https://$D | head -1
```

**Beklenen:** `1 running` ve site yine `200`.

> Çökmeyi `docker kill` ile gösterme: Docker onu "bilerek durduruldu" sayar ve yeniden başlatmaz.

---

## 10. Kalıcılık: VM'i yeniden başlat

```bash
sudo reboot
```

VM açılınca:

```bash
L=zkayadib; D=$L.42.fr
cd ~/eval/inception
docker ps                 # konteynerler kendiliğinden kalkmış olmalı
make
cd srcs && docker compose ps && cd ..
curl -skI https://$D | head -1
curl -sk "https://$D/?p=1" | grep -c "test yorumu"
```

**Beklenen:**
- Konteynerler `Up`.
- `docker compose ps` imaj adlarını gösteriyor (`sha256` yok).
- Site `200`.
- Yorum ve sayfa değişikliği hâlâ duruyor.

---

## 11. Yapılandırma değişikliği (port değiştirme)

Değerlendirici bir portu değiştirmeni isteyecek. Her senaryodan sonra
`git checkout -- .` ile dosyaları geri al.

### A. Dışarıya açık port: 443 → 8443 (en olası istek)

```bash
sed -i 's/"443:443"/"8443:443"/' srcs/docker-compose.yml
make down && make
docker exec wordpress wp option update home    https://$D:8443 --allow-root
docker exec wordpress wp option update siteurl https://$D:8443 --allow-root
curl -skI https://$D:8443 | head -1
```

**Beklenen:** `200`. Tarayıcıda `https://<login>.42.fr:8443`.

Geri al:

```bash
docker exec wordpress wp option update home    https://$D --allow-root
docker exec wordpress wp option update siteurl https://$D --allow-root
git checkout -- . && make down && make
```

### B. NGINX iç portu: 443 → 8443 (dışarısı 443 kalır)

```bash
sed -i 's/listen 443 ssl;/listen 8443 ssl;/; s/listen \[::\]:443 ssl;/listen [::]:8443 ssl;/' srcs/requirements/nginx/conf/inception.conf.template
sed -i 's/"443:443"/"443:8443"/' srcs/docker-compose.yml
make down && make
curl -skI https://$D | head -1
git checkout -- . && make down && make
```

### C. php-fpm: 9000 → 9001 (üç dosya)

```bash
sed -i 's/listen = 0.0.0.0:9000/listen = 0.0.0.0:9001/' srcs/requirements/wordpress/conf/www.conf
sed -i 's/set \$php_upstream wordpress:9000;/set $php_upstream wordpress:9001;/' srcs/requirements/nginx/conf/inception.conf.template
sed -i 's|/dev/tcp/127.0.0.1/9000|/dev/tcp/127.0.0.1/9001|' srcs/docker-compose.yml
make down && make
curl -skI https://$D | head -1
git checkout -- . && make down && make
```

### D. MariaDB: 3306 → 3307

```bash
sed -i 's/^port .*= 3306/port                    = 3307/' srcs/requirements/mariadb/conf/50-server.cnf
sed -i 's/mariadb -h mariadb -u/mariadb -h mariadb -P 3307 -u/; s/--dbhost=mariadb:3306/--dbhost=mariadb:3307/' srcs/requirements/wordpress/tools/init.sh
make down && make
docker exec wordpress wp config set DB_HOST mariadb:3307 --allow-root
curl -skI https://$D | head -1
```

Geri al:

```bash
docker exec wordpress wp config set DB_HOST mariadb:3306 --allow-root
git checkout -- . && make down && make
```

**Beklenen (her senaryo):** Değişiklikten sonra site `200`, geri aldıktan sonra yine `200`.

---

## 12. Bonus

```bash
make bonus
cd srcs && docker compose --profile bonus ps && cd ..
```

**Beklenen:** 8 konteyner `Up`, imaj adları servis adlarıyla aynı (`sha256` yok).

```bash
for c in redis ftp adminer website backup; do echo "$c: $(docker exec $c cat /proc/1/comm)"; done
```

**Beklenen:** `redis-server`, `vsftpd`, `php-fpm8.2`, `python3`, `cron`.

### Redis

```bash
docker exec wordpress wp redis status --allow-root | grep Status
curl -sk https://$D > /dev/null; docker exec redis redis-cli dbsize
```

**Beklenen:** `Status: Connected` ve 0'dan büyük bir sayı.

### Statik site (CV)

```bash
curl -skI https://$D/site/ | head -1
```

**Tarayıcıda:** `https://<login>.42.fr/site/` → CV sayfası.

### Adminer

**Tarayıcıda:** `https://<login>.42.fr/adminer/`

| Alan | Değer |
|---|---|
| System | MySQL / MariaDB |
| Server | `mariadb` |
| Username | `grep MYSQL_USER srcs/.env` |
| Password | `cat secrets/db_password.txt` |
| Database | `wordpress` |

**Beklenen:** Giriş yapılıyor, `wp_users` ve diğer tablolar görünüyor.

### FTP

```bash
FU=$(grep ^FTP_USER srcs/.env | cut -d= -f2); FP=$(cat secrets/ftp_password.txt)
curl -s ftp://$FU:$FP@$D/ --list-only | head
echo "ftp testi" > /tmp/ftp.txt
curl -s -T /tmp/ftp.txt ftp://$FU:$FP@$D/ftp-test.txt
docker exec wordpress ls -l /var/www/html/ftp-test.txt
curl -sk https://$D/ftp-test.txt
curl -s ftp://$FU:yanlis@$D/ --list-only; echo "kod: $?"     # yanlış şifre
curl -s ftp://$D/ --list-only; echo "kod: $?"                # anonim giriş
curl -s -Q "DELE ftp-test.txt" ftp://$FU:$FP@$D/ -o /dev/null
```

**Beklenen:**
- Listede `wp-config.php` var.
- Yüklenen dosyanın sahibi `www-data` ve sitede `ftp testi` görünüyor.
- Yanlış şifre ve anonim giriş başarısız (kod 0 değil).

FileZilla ile: Host `<login>.42.fr`, Port `21`, kullanıcı `FTP_USER`, şifre `secrets/ftp_password.txt`.

### Backup (kendi seçtiğim servis)

```bash
docker exec backup backup.sh
sudo ls -l /home/$L/data/backup
docker exec backup cat /etc/cron.d/inception-backup
```

**Beklenen:** Yeni bir `wordpress_<tarih>.sql.gz` dosyası ve her gün 03:00'te çalışan cron satırı.

### Bonus açıkken yeniden başlatma

```bash
sudo reboot
```

Açılınca Redis, site, `/site/`, `/adminer/` ve FTP kontrollerini tekrarla. Hepsi aynı sonucu vermeli.

---

## 13. Zorunlu kısma dönüş ve temizlik

```bash
make down && make
docker ps --format '{{.Names}}'
docker exec wordpress test -f wp-content/object-cache.php && echo VAR || echo yok
```

**Beklenen:** Sadece 3 konteyner; Redis önbellek dosyası `yok`; site `200`.

```bash
make fclean
docker ps -a; docker volume ls; ls /home/$L/data
```

**Beklenen:** Konteyner ve volume yok, `/home/<login>/data` silinmiş.

```bash
make
docker exec wordpress wp comment list --allow-root --field=comment_content
```

**Beklenen:** Temiz kurulum; eski test yorumların yok.

---

## Sorun çıkarsa

| Belirti | Muhtemel sebep | Bak |
|---|---|---|
| `missing secrets/...` | `make setup` çalıştırılmadı | `make setup LOGIN=$L` |
| Site açılmıyor, `Could not resolve host` | `/etc/hosts` satırı yok | `grep 42.fr /etc/hosts` |
| `Connection refused` | nginx çalışmıyor | `make ps`, `docker logs nginx` |
| `502 Bad Gateway` | nginx php-fpm'e ulaşamıyor | `docker logs wordpress`, port eşleşmesi |
| `Error establishing a database connection` | WordPress MariaDB'ye bağlanamıyor | `DB_HOST`, `docker logs mariadb` |
| Konteyner sürekli `Restarting` | `init.sh` hata veriyor | `docker logs <servis>` |
| `docker compose ps` dosya bulamıyor | Kök klasörde çalıştırıldı | `cd srcs` ya da `make ps` |
| Port değişikliğinden sonra site 443'e yönlendiriyor | WordPress adresi eski | `wp option update home/siteurl` |
