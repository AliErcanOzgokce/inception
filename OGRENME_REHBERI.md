# Inception: Projeyi Baştan Sona Anlama Rehberi

Bu rehber projeyi hiç bilmeyen birinin, sırayla okuyarak **her dosyanın ne işe
yaradığını ve neden öyle yazıldığını** anlaması için yazıldı. Savunmada sorulan
her şeyin cevabı burada.

Okuma sırası önerisi:

| Oturum | Bölümler | Bitince yapabilmen gereken |
|---|---|---|
| 1 | 1-3 | Mimariyi boş kâğıda çizip bir isteğin yolunu anlatmak |
| 2 | 4-6 | Makefile ve docker-compose.yml'deki her satırı açıklamak |
| 3 | 7-9 | Üç servisin Dockerfile'ını ve init.sh'ını açıklamak |
| 4 | 10-12 | PID 1, volume, secret, ağ ve TLS'i birer dakikada anlatmak |
| 5 | 13-15 | Bonusları anlatmak, port değiştirmek, soruları cevaplamak |

---

## 1. Proje ne yapıyor?

Bir **WordPress sitesini**, birbirinden ayrı üç **Docker konteynerinde** çalıştırıyoruz:

| Konteyner | Görevi | Dinlediği port | Kim ulaşabilir |
|---|---|---|---|
| **nginx** | HTTPS bağlantısını karşılar, şifrelemeyi yapar, statik dosyaları verir, PHP isteklerini WordPress'e iletir | 443 | Dış dünya (tek açık kapı) |
| **wordpress** | WordPress'in PHP kodunu php-fpm ile çalıştırır | 9000 | Sadece Docker ağı |
| **mariadb** | Yazıları, yorumları, kullanıcıları saklayan veritabanı | 3306 | Sadece Docker ağı |

```
            Sanal makine (VM)
 ┌──────────────────────────────────────────────────────────┐
 │   Docker ağı: inception                                    │
 │  ┌─────────┐  9000   ┌───────────┐  3306  ┌─────────┐      │
 │  │  nginx  │ ──────▶ │ wordpress │ ─────▶ │ mariadb │      │
 │  └─────────┘         └───────────┘        └─────────┘      │
 │      ▲  │                 │                    │           │
 └──────┼──┼─────────────────┼────────────────────┼───────────┘
   443  │  └──── volume: wordpress ───┘    volume: mariadb
 Tarayıcı       /home/<login>/data/wordpress   /home/<login>/data/mariadb
```

Tek cümleyle anlat: *"Üç servisli bir altyapı kurdum. NGINX dışarıya açık tek
nokta ve sadece TLS 1.2 ile 1.3 kabul ediyor. PHP isteklerini FastCGI ile
WordPress konteynerindeki php-fpm'e iletiyor, o da verileri MariaDB'den alıyor.
Konteynerler özel bir bridge ağında birbirini servis adıyla buluyor. Veriler iki
named volume'da, şifreler Docker secret'larında duruyor."*

---

## 2. Önce kavramlar

| Kavram | Basitçe | Bizde |
|---|---|---|
| **Image (imaj)** | Bir konteynerin salt okunur şablonu. Sınıf gibi. | `nginx:inception`, `wordpress:inception`, `mariadb:inception` |
| **Container (konteyner)** | İmajdan çalıştırılan, izole bir süreç. Nesne gibi. | Servis başına bir tane |
| **Dockerfile** | İmajın nasıl yapılacağını anlatan tarif | Her servisin kendi klasöründe |
| **Docker Compose** | Birden fazla konteyneri tek bir dosyadan birlikte yönetir | `srcs/docker-compose.yml` |
| **Volume** | Konteyner silinse de kalan veri alanı | `mariadb`, `wordpress` |
| **Network (ağ)** | Konteynerleri birbirine bağlayan sanal switch | `inception` |
| **Secret** | Şifreyi dosya olarak, sadece isteyen konteynere veren mekanizma | `/run/secrets/...` |
| **PID 1** | Konteynerin ana süreci. O biterse konteyner durur. | `nginx`, `php-fpm8.2`, `mariadbd` |

### Konteyner sanal makine değildir

| | Sanal makine | Docker konteyneri |
|---|---|---|
| Çekirdek (kernel) | Kendi çekirdeği var | Host'un çekirdeğini paylaşır |
| İçinde ne var | Tam bir işletim sistemi | Sadece uygulama ve kütüphaneleri |
| Açılış süresi | Dakikalar | Saniyeler |
| Boyut | GB'lar | Yüzlerce MB |
| İzolasyon | Daha güçlü | Daha hafif |

Konteyneri izole eden iki Linux özelliği var:
- **Namespace:** Sürecin *ne görebileceğini* sınırlar (kendi süreç listesi, ağı, dosya sistemi).
- **Cgroup:** Sürecin *ne kadar kaynak* kullanabileceğini sınırlar (CPU, RAM).

### İmaj katmanları

Dockerfile'daki `FROM`, `RUN`, `COPY` satırları imaja birer **katman** ekler. Katmanlar
üst üste biner ve salt okunurdur. Bu yüzden:

```dockerfile
RUN apt-get update \
    && apt-get install -y ... \
    && rm -rf /var/lib/apt/lists/*
```

İndirme, kurma ve temizleme **tek bir `RUN`** içinde. Ayrı `RUN` satırları olsaydı silinen
dosyalar alttaki katmanda kalır, imaj küçülmezdi.

Docker değişmeyen adımları tekrar çalıştırmaz (**build cache**). Bu yüzden paket kurulumu
üstte, sık değişen `conf` ve `init.sh` kopyalamaları altta.

---

## 3. Bir isteğin yolculuğu

Tarayıcıya `https://<login>.42.fr` yazdığında:

1. `/etc/hosts` dosyası bu adı `127.0.0.1` adresine çevirir. İstek VM'in 443 portuna gider.
2. Docker, VM'in 443 portunu nginx konteynerinin 443 portuna bağlar (`ports: "443:443"`).
3. NGINX TLS el sıkışmasını yapar ve şifreyi çözer.
4. İstenen şey resim ya da CSS ise NGINX onu volume'dan kendisi okuyup verir.
   PHP gerekiyorsa isteği **FastCGI** protokolüyle `wordpress:9000` adresine yollar.
5. php-fpm WordPress kodunu çalıştırır, veriler için `mariadb:3306` adresine SQL sorgusu atar.
6. Üretilen HTML aynı yoldan geri döner, NGINX şifreleyip tarayıcıya gönderir.

`wordpress` ve `mariadb` adlarını IP'ye **Docker'ın iç DNS'i** çevirir. Kimse IP bilmez.

---

## 4. Klasör yapısı

```
inception/
├── Makefile                  Her şeyi tek komutla kurar
├── README.md                 Proje açıklaması (İngilizce, zorunlu)
├── USER_DOC.md               Kullanıcı dokümanı (zorunlu)
├── DEV_DOC.md                Geliştirici dokümanı (zorunlu)
├── TEST_GUIDE.md             Adım adım test
├── OGRENME_REHBERI.md        Bu dosya
├── .gitignore                Şifreler ve .env git'e girmesin
├── secrets/                  Şifre dosyaları (git'e girmez)
│   ├── db_password.txt
│   ├── db_root_password.txt
│   ├── credentials.txt
│   └── ftp_password.txt      (bonus)
└── srcs/
    ├── docker-compose.yml    Bütün servislerin tarifi
    ├── .env.example          .env için şablon (şifre yok)
    ├── .env                  Ayarlar (git'e girmez)
    └── requirements/
        ├── mariadb/    Dockerfile, conf/50-server.cnf, tools/init.sh
        ├── wordpress/  Dockerfile, conf/www.conf, tools/init.sh
        ├── nginx/      Dockerfile, conf/inception.conf.template, tools/init.sh
        └── bonus/      redis, ftp, adminer, website, backup
```

**Neden böyle?** (savunmada sorulur)
- `Makefile` kökte: subject şart koşuyor.
- `srcs/`: yapılandırma için gereken her şey burada olmalı.
- Her servisin kendi klasörü kendi imajının **build context**'idir: build sırasında
  başka servisin dosyalarını göremez.
- Her servis klasöründe aynı düzen: `Dockerfile` + `conf/` (ayar dosyası) + `tools/` (script).

---

## 5. Makefile

```makefile
-include srcs/.env
LOGIN     ?= $(shell whoami)
DATA_PATH ?= /home/$(LOGIN)/data
COMPOSE    = docker compose -f srcs/docker-compose.yml
export BUILDX_NO_DEFAULT_ATTESTATIONS := 1
COMPOSE_ALL = $(COMPOSE) --profile bonus
```

| Satır | Ne yapıyor |
|---|---|
| `-include srcs/.env` | `.env` dosyasını okur, `LOGIN` ve `DATA_PATH` değişkenlerini alır. Baştaki `-` "dosya yoksa hata verme" demek. |
| `LOGIN ?= ...` | `.env` yoksa login'i `whoami` ile bulur. `?=` "daha önce tanımlanmadıysa" demek. |
| `COMPOSE = ...` | Uzun komutu kısaltır. Compose dosyası `srcs/` içinde olduğu için `-f` ile yolu veriyoruz. |
| `BUILDX_NO_DEFAULT_ATTESTATIONS` | Yeni Docker sürümlerinde her derlemede imaja değişen bir ek (provenance) konuyor. Bu ek kapatılmazsa ikinci `make` sonrası `docker compose ps` imaj adı yerine `sha256:...` gösteriyordu. |
| `COMPOSE_ALL` | Bonus servislerini de gören hâli. `down`, `stop`, `clean` gibi komutlar bonusları da kapsasın diye. |

### Hedefler (target)

| Komut | Ne yapar |
|---|---|
| `make setup` | `srcs/.env` ve `secrets/*.txt` dosyalarını rastgele şifrelerle oluşturur (sadece eksik olanları) |
| `make` | Veri klasörlerini açar, zorunlu 3 servisi derler ve başlatır |
| `make bonus` | Aynısı, artı 5 bonus servisi |
| `make ps` | Konteynerlerin durumu |
| `make logs` | Bütün logları canlı izle |
| `make stop` / `make start` | Silmeden durdur / başlat |
| `make down` | Konteynerleri ve ağı sil (veri kalır) |
| `make clean` | Konteyner + imaj + volume sil (host'taki veri kalır) |
| `make fclean` | Üstüne `/home/<login>/data` klasörünü de siler |
| `make re` | `fclean` + `make` |

```makefile
all: check
	mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress
	BONUS=0 $(COMPOSE) up -d --build
```

- `all: check` → önce `check` hedefi çalışır: `.env` ve şifre dosyaları yoksa durur.
- `mkdir -p` → volume'ların göstereceği klasörler. **Klasör yoksa volume bağlanamaz.**
- `up -d --build` → `-d` arka planda çalıştırır, `--build` imajları derler (değişmeyen adımlar cache'ten gelir).
- `BONUS=0` → WordPress'e "bonus modu kapalı" der (bkz. bölüm 13).

Makefile'da kabuk değişkenleri `$$f` diye yazılır, çünkü tek `$` Make'in kendisine ait.
Satır başındaki `@` komutun ekrana yazılmasını engeller.

| Komut | Konteyner | İmaj | Volume | Veri (`/home/<login>/data`) |
|---|---|---|---|---|
| `make stop` | durur | kalır | kalır | kalır |
| `make down` | silinir | kalır | kalır | kalır |
| `make clean` | silinir | silinir | silinir | **kalır** |
| `make fclean` | silinir | silinir | silinir | **silinir** |

---

## 6. `.env`, secret'lar ve docker-compose.yml

### `.env`: şifre olmayan ayarlar

```
LOGIN=zkayadib
DOMAIN_NAME=zkayadib.42.fr
DATA_PATH=/home/zkayadib/data
MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser
WP_TITLE=Inception
WP_ADMIN_USER=zkayadib
WP_USER=editor42
...
```

### `secrets/`: şifreler

| Dosya | İçinde |
|---|---|
| `db_password.txt` | WordPress'in veritabanı kullanıcısının şifresi |
| `db_root_password.txt` | MariaDB root şifresi |
| `credentials.txt` | `WP_ADMIN_PASSWORD=...` ve `WP_USER_PASSWORD=...` |
| `ftp_password.txt` | FTP kullanıcısının şifresi (bonus) |

İkisi de `.gitignore` sayesinde **git'e girmez**. Repoda şifre bulunursa not 0 olur.

**Neden şifreler `.env`'de değil?**

| | `.env` (ortam değişkeni) | Docker secret |
|---|---|---|
| Konteynerde nerede | Sürecin ortamında | `/run/secrets/<ad>` dosyasında |
| `docker inspect` ile | Değeri **görünür** | Değeri görünmez |
| Kim görür | Konteynerdeki bütün süreçler | Sadece secret'ı isteyen servis |

```bash
docker inspect -f '{{.Config.Env}}' mariadb   # kullanıcı adı görünür, şifre yok
docker exec mariadb ls /run/secrets           # db_password db_root_password
docker exec nginx ls /run/secrets             # hata: nginx'e hiç secret verilmedi
```

### docker-compose.yml, parça parça

**Bir servis (mariadb):**

```yaml
mariadb:
  build: requirements/mariadb      # imajı bu klasördeki Dockerfile'dan derle
  image: mariadb:inception         # imajın adı = servis adı, etiket latest değil
  container_name: mariadb          # konteynerin sabit adı
  env_file: .env                   # .env'deki değişkenleri konteynere ver
  secrets:                         # sadece bu iki şifre bu konteynere
    - db_password
    - db_root_password
  volumes:
    - mariadb:/var/lib/mysql       # named volume'u veritabanı klasörüne bağla
  networks:
    - inception
  healthcheck:                     # "hazır mı?" testi
    test: ["CMD-SHELL", "mariadb-admin ping -u $$MYSQL_USER -p$$(cat /run/secrets/db_password) --silent"]
    interval: 5s
    timeout: 3s
    retries: 10
  restart: always                  # çökerse ya da VM açılınca yeniden başlat
```

- `image: mariadb:inception` yazmasaydık Docker `latest` etiketini verirdi; subject bunu yasaklıyor.
  Bu bir indirme değil, kendi derlediğimiz imaja verdiğimiz isim.
- `$$` → Compose'a "bu `$` senin değil" der. Değişken konteynerin **içinde** açılır.
- `healthcheck`: 5 saniyede bir dener, art arda 10 hata olursa `unhealthy` olur.

**Başlama sırası (wordpress):**

```yaml
depends_on:
  mariadb:
    condition: service_healthy     # mariadb HAZIR olmadan başlama
  redis:
    condition: service_started
    required: false                # redis sadece bonusta var; yoksa bekleme
healthcheck:
  test: ["CMD", "bash", "-c", "</dev/tcp/127.0.0.1/9000"]
  start_period: 300s
```

- Sadece `depends_on: - mariadb` yazsaydık konteynerin **başlamasını** beklerdi, **hazır olmasını** değil.
- WordPress'in testi: 9000 portuna bağlanmayı dener. php-fpm `init.sh`'ın en son adımında açıldığı
  için port açıksa kurulum bitmiş demektir. `/dev/tcp` bash'e ait bir özellik.
- `start_period: 300s` → ilk kurulum yavaşsa, ilk 5 dakikadaki hatalar sayılmaz.

Sıra: **mariadb hazır → wordpress başlar → wordpress hazır → nginx başlar.**

**NGINX:**

```yaml
ports:
  - "443:443"                      # host:konteyner. Bütün projede dışa açık TEK port
volumes:
  - wordpress:/var/www/html:ro     # WordPress dosyalarını salt okunur görür
```

NGINX resim ve CSS dosyalarını kendisi vereceği için WordPress volume'unu görüyor.
`:ro` (read-only) çünkü NGINX'in yazmasına gerek yok.

**Volume'lar:**

```yaml
volumes:
  mariadb:
    name: mariadb
    driver: local
    driver_opts:
      type: none
      o: bind
      device: ${DATA_PATH}/mariadb
```

Normalde named volume verisi `/var/lib/docker/volumes` altında durur. Subject verinin
`/home/<login>/data` içinde olmasını istediği için `driver_opts` ile yerini belirtiyoruz.

> **En tehlikeli soru:** "`o: bind` yazmışsın, bu bind mount değil mi?"
>
> **Cevap:** Hayır, Docker açısından **named volume**. `volumes:` altında tanımlı, adı var,
> `docker volume ls` ile görünüyor ve Docker yönetiyor. `driver_opts` sadece `local`
> sürücüsüne verinin diskte nereye konacağını söylüyor. Subject de tam bunu istiyor.
>
> Kanıt: `docker inspect -f '{{range .Mounts}}{{.Type}} {{.Destination}}{{println}}{{end}}' wordpress`
> çıktısında tür `volume` yazar.

**Ağ:**

```yaml
networks:
  inception:
    name: inception
    driver: bridge
```

Kendi bridge ağımız. Bu ağdaki konteynerler birbirini **servis adıyla** bulur.
Docker'ın varsayılan `bridge` ağında isimle bulma çalışmaz.

**Secret'lar:**

```yaml
secrets:
  db_password:
    file: ../secrets/db_password.txt
```

Alttaki `secrets:` bloğu dosyaları **tanımlar**. Servislerin içindeki `secrets:` ise
hangisinin hangi konteynere **verileceğini** söyler. Yol compose dosyasına göre: `srcs/../secrets/`.

---

## 7. MariaDB

### Dockerfile

```dockerfile
FROM debian:bookworm
RUN apt-get update \
    && apt-get install -y --no-install-recommends mariadb-server mariadb-client \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/mysqld \
    && chown mysql:mysql /run/mysqld
COPY conf/50-server.cnf /etc/mysql/mariadb.conf.d/50-server.cnf
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh
EXPOSE 3306
ENTRYPOINT ["init.sh"]
CMD ["mariadbd", "--user=mysql"]
```

| Satır | Neden |
|---|---|
| `FROM debian:bookworm` | Debian 12. Güncel kararlı sürüm 13 (trixie) olduğu için **sondan bir önceki** bookworm. |
| `--no-install-recommends` | Önerilen ekstra paketleri kurmaz, imaj küçük kalır. |
| `rm -rf /var/lib/apt/lists/*` | Paket listesini siler, imaj küçülür. |
| `mkdir /run/mysqld` | Soket ve PID dosyasının klasörü, sahibi `mysql`. |
| `EXPOSE 3306` | Sadece **bilgi notu**. Port açmaz. Silsen de proje çalışır. |
| `ENTRYPOINT` + `CMD` | Docker `init.sh mariadbd --user=mysql` çalıştırır (bkz. bölüm 10). |
| `--user=mysql` | Sunucu root olarak çalışmasın. |

### conf/50-server.cnf

```ini
[mysqld]
port          = 3306
bind-address  = 0.0.0.0
datadir       = /var/lib/mysql
...
```

**En önemli satır `bind-address = 0.0.0.0`.** Debian'ın varsayılanı `127.0.0.1`, yani sadece
kendi konteynerinden gelen bağlantıyı kabul eder. Öyle kalsa WordPress bağlanamazdı.
Port yine de dışarıya açık değil, çünkü compose'da mariadb için `ports:` yok.

### tools/init.sh

```bash
DB_PASSWORD="$(cat /run/secrets/db_password)"         # şifreler secret dosyasından
DB_ROOT_PASSWORD="$(cat /run/secrets/db_root_password)"

chown -R mysql:mysql /var/lib/mysql                    # host'ta açılan klasörün sahibi

if [ ! -d /var/lib/mysql/mysql ]; then                 # ilk açılış mı?
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql
fi

if [ ! -d "/var/lib/mysql/${MYSQL_DATABASE}" ]; then   # veritabanı yoksa oluştur
    mariadbd --user=mysql --bootstrap <<EOF
FLUSH PRIVILEGES;
CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${DB_PASSWORD}';
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASSWORD}';
DELETE FROM mysql.user WHERE User='';
FLUSH PRIVILEGES;
EOF
fi

exec "$@"                                              # mariadbd PID 1 olur
```

| Parça | Açıklama |
|---|---|
| `set -e` (en üstte) | Bir komut hata verirse script durur, yarım kurulumla devam etmez. |
| `if [ ! -d ... ]` | Veri zaten varsa atla. **Yeniden başlatınca verinin korunmasını bu sağlar.** |
| `mariadb-install-db` | Boş klasöre MariaDB'nin sistem tablolarını kurar. |
| `--bootstrap` | Sunucu ağ açmadan verilen SQL'i çalıştırıp kapanır. Geçici sunucu açmaya gerek kalmaz. |
| `'wpuser'@'%'` | `%` = "her adresten bağlanabilir". WordPress başka bir konteynerde olduğu için gerekli. |
| `'root'@'localhost'` | root sadece konteynerin içinden girebilir. |
| `\`` | Bash'te ters tırnak "komut çalıştır" demek; SQL'e aynen gitsin diye önüne `\` konur. |
| `<<EOF ... EOF` | Çok satırlı girdi (heredoc). |

---

## 8. WordPress

### Dockerfile

```dockerfile
FROM debian:bookworm
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        php8.2-fpm php8.2-mysql php8.2-curl php8.2-gd php8.2-mbstring \
        php8.2-xml php8.2-zip php8.2-intl php8.2-redis \
        mariadb-client curl ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /run/php
RUN curl -fsSL -o /usr/local/bin/wp \
        https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar \
    && chmod +x /usr/local/bin/wp
COPY conf/www.conf /etc/php/8.2/fpm/pool.d/www.conf
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh
WORKDIR /var/www/html
EXPOSE 9000
ENTRYPOINT ["init.sh"]
CMD ["php-fpm8.2", "-F"]
```

| Parça | Neden |
|---|---|
| `php8.2-fpm` | PHP kodunu çalıştıran süreç yöneticisi. |
| `php8.2-mysql` | Olmazsa WordPress veritabanına bağlanamaz. |
| `php8.2-redis` | Bonus: Redis önbelleği için. |
| `mariadb-client` | Veritabanının hazır olmasını beklemek için. |
| **WP-CLI** (`wp`) | WordPress'i tarayıcıdaki kurulum ekranı olmadan komut satırından kurar. Hazır Docker imajı değil, tek dosyalık bir araç. |
| `WORKDIR /var/www/html` | Sonraki komutlar bu klasörde çalışır. |
| `nginx` **yok** | Subject: WordPress konteynerinde NGINX olmamalı. |
| `php-fpm8.2 -F` | `-F` = ön planda çalış (PID 1 olabilsin). |

### conf/www.conf

```ini
[www]
user = www-data
group = www-data
listen = 0.0.0.0:9000
pm = dynamic
pm.max_children = 10
...
```

- `listen = 0.0.0.0:9000`: Debian'ın varsayılanı bir unix soket dosyası. O dosyaya başka
  konteynerden erişilemez, bu yüzden TCP portuna çevirdik.
- `pm = dynamic`: yüke göre işçi süreç sayısını ayarlar (2 ile başlar, en fazla 10).
- `user = www-data`: isteği işleyen süreçler root değil.

### tools/init.sh

Sırasıyla:

1. **Şifreleri oku.** `credentials.txt` dosyasını satır satır okur, `=` işaretinden böler:
   ```bash
   while IFS='=' read -r key value; do
       case "$key" in
           WP_ADMIN_PASSWORD) WP_ADMIN_PASSWORD="$value" ;;
           WP_USER_PASSWORD)  WP_USER_PASSWORD="$value" ;;
       esac
   done < /run/secrets/credentials
   ```
2. **Değişkenleri kontrol et.** `: "${DOMAIN_NAME:?}"` → değişken boşsa hata verip çıkar.
   Baştaki `:` hiçbir şey yapmayan bir komut, sadece kontrolü tetikler.
3. **Yönetici adında "admin" var mı?** Varsa kurmaz (subject yasaklıyor).
   `grep -qi`: `-q` sessiz, `-i` büyük/küçük harf ayırmaz.
4. **MariaDB'yi bekle.** En fazla 30 kez dener, başarınca `break` ile çıkar. Sonsuz döngü değil.
5. **İlk açılışsa WordPress'i kur** (`wp-config.php` yoksa):
   - `wp core download` → WordPress dosyalarını volume'a indirir.
   - `wp config create` → `wp-config.php` dosyasını üretir. `--dbhost=mariadb:3306` servis adı ve port.
   - `wp core install` → tabloları, siteyi ve **yöneticiyi** kurar. Kurulum ekranını bu yüzden görmeyiz.
   - `wp user create ... --role=author` → ikinci kullanıcı (`editor42`).
6. **Bonus modunda Redis'i aç**, değilse kapat (bölüm 13).
7. `chown -R www-data:www-data /var/www/html` → dosyalar php-fpm'in kullanıcısına ait olsun,
   yoksa resim yükleme çalışmaz.
8. `exec "$@"` → php-fpm PID 1 olur.

`--allow-root`: WP-CLI güvenlik için root olarak çalışmayı reddeder. Script konteynerde root
olarak çalıştığı için izni açıkça veriyoruz.

---

## 9. NGINX

### Dockerfile

```dockerfile
FROM debian:bookworm
RUN apt-get update \
    && apt-get install -y --no-install-recommends nginx openssl \
    && rm -rf /var/lib/apt/lists/* \
    && rm -f /etc/nginx/sites-enabled/default \
    && rm -rf /var/www/html/* \
    && mkdir -p /etc/nginx/ssl
COPY conf/inception.conf.template /etc/nginx/templates/inception.conf.template
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh
EXPOSE 443
ENTRYPOINT ["init.sh"]
CMD ["nginx", "-g", "daemon off;"]
```

- `rm sites-enabled/default` → Debian'ın hazır **80 portu** ayarını siler. Kalsaydı NGINX 80'i de dinlerdi.
- `rm /var/www/html/*` → varsayılan karşılama sayfasını siler.
- `daemon off;` → NGINX normalde kendini arka plana atar ve ilk süreç çıkar; konteynerde bu
  "PID 1 bitti" demek ve konteyner kapanır. Ön planda tutuyoruz.

### conf/inception.conf.template

```nginx
server {
    listen 443 ssl;                          # sadece 443, TLS ile. listen 80 yok
    server_name __DOMAIN_NAME__;             # init.sh gerçek alan adını yazar

    ssl_certificate     /etc/nginx/ssl/inception.crt;
    ssl_certificate_key /etc/nginx/ssl/inception.key;
    ssl_protocols       TLSv1.2 TLSv1.3;     # sadece 1.2 ve 1.3

    root  /var/www/html;                     # WordPress dosyaları
    index index.php index.html;

    location / {
        try_files $uri $uri/ /index.php?$args;
    }

    resolver 127.0.0.11 valid=10s ipv6=off;
    set $php_upstream wordpress:9000;

    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass $php_upstream;          # PHP'yi WordPress konteynerine yolla
    }
}
```

| Satır | Açıklama |
|---|---|
| `try_files $uri $uri/ /index.php?$args` | Sırayla dener: böyle bir dosya var mı, klasör var mı, yoksa `index.php`'ye ver. WordPress'in güzel adresleri böyle çalışır. |
| `location ~ \.php$` | `~` düzenli ifade demek; adı `.php` ile biten her istek. |
| `root /var/www/html` | WordPress konteynerindekiyle **aynı yol** olmalı, çünkü php-fpm'e dosyanın tam yolu gönderilir. |
| `resolver 127.0.0.11` | Docker'ın iç DNS'i. |
| `set $php_upstream ...` + `fastcgi_pass $php_upstream` | Değişken kullanınca NGINX `wordpress` adını **her istekte** sorar. Değişkensiz yazılsa sadece açılışta sorardı; WordPress yeniden başlayıp yeni IP alırsa NGINX eski IP'ye gider ve **502** verirdi. |
| `include snippets/fastcgi-php.conf` | Debian'la gelen hazır FastCGI ayarları. |

**NGINX PHP çalıştırabilir mi?** Hayır. Sadece FastCGI ile php-fpm'e iletir, onu php-fpm çalıştırır.

### tools/init.sh

```bash
if [ ! -f /etc/nginx/ssl/inception.crt ]; then
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
        -keyout /etc/nginx/ssl/inception.key \
        -out    /etc/nginx/ssl/inception.crt \
        -subj   "/C=TR/L=Kocaeli/O=42/CN=${DOMAIN_NAME}"
fi
sed "s/__DOMAIN_NAME__/${DOMAIN_NAME}/g" \
    /etc/nginx/templates/inception.conf.template > /etc/nginx/conf.d/inception.conf
exec "$@"
```

- `openssl req -x509` → doğrudan kendinden imzalı (**self-signed**) sertifika üretir.
- `-nodes` → anahtara parola koyma (yoksa NGINX açılırken parola sorardı).
- `rsa:2048` anahtar türü, `-days 365` geçerlilik, `CN` alan adı.
- `sed` → şablondaki `__DOMAIN_NAME__` yerine gerçek alan adını yazar. NGINX ayar dosyaları ortam
  değişkeni okuyamadığı için gerekli.

---

## 10. En önemli kavram: PID 1, `exec` ve yasaklı komutlar

**Kural:** Konteyner, PID 1 yaşadığı sürece yaşar. PID 1 biterse konteyner durur.

Üç Dockerfile da aynı düzeni kullanıyor:

```dockerfile
ENTRYPOINT ["init.sh"]
CMD ["nginx", "-g", "daemon off;"]
```

Docker ikisini birleştirir: `init.sh nginx -g "daemon off;"`. Yani **CMD, ENTRYPOINT'e argüman olur.**

```
 PID 1: bash init.sh   ──kurulum bitti──▶   exec "$@"   ──▶   PID 1: nginx
 (kurulumu yapar)                        (yerini bırakır)    (aynı PID, yeni program)
```

- `"$@"` → script'e verilen bütün argümanlar. Burada CMD'nin kendisi.
- `exec` → yeni süreç **açmaz**. Çalışan bash'in **yerine** o programı koyar, PID değişmez.
- `exec` olmasaydı PID 1 bash kalırdı. `docker stop`'un gönderdiği SIGTERM sinyali sunucuya
  ulaşmaz, Docker 10 saniye bekleyip SIGKILL ile öldürürdü. Veritabanı düzgün kapanmazdı.

Canlı göster:

```bash
docker exec nginx     cat /proc/1/comm    # nginx
docker exec wordpress cat /proc/1/comm    # php-fpm8.2
docker exec mariadb   cat /proc/1/comm    # mariadbd
```

**`tail -f`, `sleep infinity`, `while true` neden yasak?** Konteyneri yapay olarak ayakta tutarlar.
1. **Çökme görünmez:** Asıl sunucu ölse bile PID 1 (`sleep`) yaşadığı için Docker konteyneri sağlam sanır, yeniden başlatmaz.
2. **Temiz kapanma olmaz:** SIGTERM sunucuya değil `sleep`'e gider.

**Bizdeki döngüler sorulursa:** WordPress `init.sh` içindeki iki döngü de **sonlu**: `for i in $(seq 1 30)`
en fazla 30 kez döner, `while read` dosyanın satırları bitince durur. İçlerindeki `sleep` iki
deneme arasında bekler, konteyneri ayakta tutmaz.

**Çökme sonrası yeniden başlama:** `restart: always` sayesinde.

```bash
docker exec mariadb sh -c 'kill 1'
docker inspect -f '{{.RestartCount}}' mariadb    # 1 artar
```

`docker kill` ile gösterme: Docker onu "kullanıcı bilerek durdurdu" sayar ve yeniden başlatmaz.

---

## 11. Ağ: Docker network ve host network

- **Bizimki (`inception`, bridge):** Konteynerler sanal bir switch'e bağlı gibi. Aynı ağdakiler
  birbirine isimle ulaşıyor. Dışarıdan sadece `ports:` ile açtığım 443'e girilebiliyor.
- **`network: host` (yasak):** Konteyner host'un ağını doğrudan kullanır, izolasyon kalkar.
  3306 ve 9000 dışarıya açılırdı.
- **`links:` / `--link` (yasak):** Eski, terk edilmiş bir yöntem. Ağ içi DNS aynı işi yapıyor.

**`EXPOSE` ile `ports` farkı:** `EXPOSE` hiçbir portu açmaz, sadece "bu imaj bu portu dinler" diye
not düşer. Portu host'a açan compose'daki `ports:` satırı. Uygulamanın hangi portu dinleyeceğini
ise kendi ayar dosyası belirler (`listen 443 ssl`, `listen = 0.0.0.0:9000`, `port = 3306`).

---

## 12. TLS ve sertifika

TLS üç şey sağlar: **gizlilik** (trafik şifreli), **bütünlük** (yolda değiştirilirse fark edilir),
**kimlik doğrulama** (sunucu gerçekten o sunucu mu).

- TLS 1.0 ve 1.1 eski ve zayıf olduğu için kapalı (`ssl_protocols TLSv1.2 TLSv1.3;`).
- Sertifikamız **self-signed**: tanınan bir otorite değil, biz imzaladık. Şifreleme tam çalışır
  ama tarayıcı kimliği doğrulayamadığı için uyarı verir. Değerlendirme bunu kabul ediyor.
- Sertifika (`.crt`) herkese açık, özel anahtar (`.key`) sunucuda gizli kalır.
- Sertifika konteynerin içinde üretiliyor. Konteyner yeniden oluşturulursa yenisi üretilir ve
  tarayıcı uyarıyı tekrar gösterir. Bu normal.

```bash
echo | openssl s_client -connect <login>.42.fr:443 -tls1_2 2>/dev/null | grep "New,"   # bağlanır
echo | openssl s_client -connect <login>.42.fr:443 -tls1_3 2>/dev/null | grep "New,"   # bağlanır
curl -I http://<login>.42.fr                                                           # bağlanamaz
```

---

## 13. Bonus servisleri

`make bonus` ile 5 servis daha başlar. Hepsi compose dosyasında `profiles: [bonus]` ile işaretli,
bu yüzden düz `make` onları başlatmaz. Her biri kendi Dockerfile'ı ile `debian:bookworm` üzerinde
ve her birinde PID 1 gerçek sunucu.

| Servis | Ne yapar | PID 1 | Erişim |
|---|---|---|---|
| **redis** | WordPress için önbellek | `redis-server` | Sadece iç ağ |
| **ftp** | WordPress dosyalarına FTP erişimi | `vsftpd` | Port 21 ve 21100-21110 |
| **adminer** | Tarayıcıdan veritabanı yönetimi | `php-fpm8.2` | `https://<login>.42.fr/adminer/` |
| **website** | PHP'siz statik CV sayfası | `python3` | `https://<login>.42.fr/site/` |
| **backup** | Her gün veritabanı yedeği (kendi seçtiğim servis) | `cron` | `/home/<login>/data/backup` |

### Redis

- `conf/inception.conf`: `bind 0.0.0.0` (WordPress bağlanabilsin), `daemonize no` (ön planda),
  `maxmemory 64mb` + `allkeys-lru` (bellek dolunca en az kullanılanı sil), `save ""` (diske yazma, saf önbellek).
- WordPress tarafı: `make bonus` WordPress'e `BONUS=1` ortam değişkenini verir. `init.sh` bunu görünce
  `redis-cache` eklentisini kurar ve önbelleği açar. Düz `make` ile `BONUS=0` olur ve önbellek
  dosyası kaldırılır; WordPress Redis'siz de çalışır.
- `BONUS` değeri değişince compose WordPress konteynerini kendiliğinden yeniden oluşturur;
  modlar arasında geçişi bu sağlar.

```bash
docker exec wordpress wp redis status --allow-root   # Status: Connected
```

### FTP (vsftpd)

- Tek kullanıcı (`FTP_USER`, varsayılan `ftp42`), şifresi `secrets/ftp_password.txt` (secret).
- Kullanıcı `/var/www/html` klasörüne kilitli (`chroot_local_user=YES`), anonim giriş kapalı.
- FTP kullanıcısı `www-data` ile aynı kullanıcı numarasına (uid 33) sahip. Böylece yüklediği
  dosyalar `www-data`'ya ait olur ve WordPress onları okuyup güncelleyebilir.
- **Pasif mod:** Veri bağlantıları 21100-21110 portlarından gider. `pasv_address` istemciye
  hangi adrese bağlanacağını söyler (`FTP_PASV_ADDRESS`, varsayılan `127.0.0.1`).

### Adminer

- Tek bir PHP dosyası, kendi php-fpm'iyle ayrı bir konteynerde.
- NGINX `/adminer/` adresine gelen istekleri `adminer:9000`'a yollar. Ayrı port açılmadı,
  tek giriş noktası yine NGINX.

### Website (statik CV)

- Saf HTML ve birkaç satır CSS, PHP yok.
- Python'un hazır `http.server` modülü sunuyor (8080, sadece iç ağ).
- NGINX `/site/` adresini bu konteynere yönlendirir (`proxy_pass`).

### Backup (kendi seçimim)

**Neden faydalı?** Volume'lar veriyi yeniden başlatmaya karşı korur, ama yanlışlıkla silinen bir
yazıya, bozuk bir eklenti güncellemesine ya da `make fclean`'e karşı korumaz. Günlük yedekler
bilinen iyi bir duruma dönmeyi sağlar.

- `cron -f` ön planda çalışan gerçek bir zamanlayıcı (sonsuz döngü değil).
- Her gün 03:00'te `mariadb-dump` ile veritabanını alır, `gzip` ile sıkıştırır, son 7 yedeği tutar.

```bash
docker exec backup backup.sh                 # şimdi bir yedek al
sudo ls /home/<login>/data/backup
```

---

## 14. Veri neden kalıcı?

Veri konteynerde değil, `/home/<login>/data` içindeki volume'larda. Ayrıca `init.sh`'lar eski
kurulumu görünce yeniden kurmuyor: MariaDB veritabanı klasörüne, WordPress `wp-config.php`
dosyasına bakıyor.

| Ne yaparsan | Veri |
|---|---|
| `kill 1` (çökme) | Kalır, konteyner kendiliğinden kalkar |
| `sudo reboot` | Kalır, konteynerler kendiliğinden kalkar |
| `make down && make` | Kalır |
| `make clean` | Kalır (sadece Docker nesneleri silinir) |
| `make fclean` | **Silinir** |

`secrets/credentials.txt` içindeki şifreyi sonradan değiştirmek WordPress şifresini değiştirmez:
şifreler sadece ilk kurulumda kullanılır. Sonrasında panelden değiştirilir ya da
`make fclean && make` ile baştan kurulur.

---

## 15. Port değiştirme (değerlendirmede kesin istenir)

**Genel kural:** Dosyaları değiştir, sonra `make down && make`.

| Değiştirilecek port | Hangi dosyalar |
|---|---|
| **443 dış** (en sık) | `docker-compose.yml`: `"8443:443"`, sonra `wp option update home` ve `siteurl` |
| 443 iç | `inception.conf.template`: `listen 8443 ssl;` ve compose: `"443:8443"` |
| 9000 (php-fpm) | `www.conf`: `listen`, `inception.conf.template`: `set $php_upstream wordpress:9001;`, compose healthcheck |
| 3306 (mariadb) | `50-server.cnf`: `port`, WordPress `init.sh`: `-P` ve `--dbhost`, sonra `wp config set DB_HOST` |

**Dış portu 8443 yaptın, site seni 443'e yolluyor. Neden?** WordPress kendi adresini veritabanında
tutuyor. `home` ve `siteurl` güncellenmezse eski adrese yönlendirir:

```bash
docker exec wordpress wp option update home    https://<login>.42.fr:8443 --allow-root
docker exec wordpress wp option update siteurl https://<login>.42.fr:8443 --allow-root
```

**MariaDB portunda neden `wp config set` gerekiyor?** `wp-config.php` volume'da duruyor ve
`init.sh` onu yeniden üretmiyor. Güncellemezsen "Error establishing a database connection" alırsın.

Adım adım uygulamalı hâli `TEST_GUIDE.md` içinde.

---

## 16. Savunma soruları ve kısa cevaplar

Önce kendin sesli cevapla, sonra kontrol et.

| # | Soru | Cevap |
|---|---|---|
| 1 | Konteyner ile VM arasındaki temel fark? | Konteyner host'un çekirdeğini paylaşır, VM'in kendi çekirdeği var. |
| 2 | İmaj ile konteyner farkı? | İmaj salt okunur şablon, konteyner onun çalışan örneği. |
| 3 | Docker Compose ne işe yarar? Compose'suz farkı? | Birden fazla konteyneri ağ, volume, secret ve sırasıyla tek dosyadan yönetir. İmaj aynı; Compose olmadan her şeyi uzun `docker run` komutlarıyla elle verirdik. |
| 4 | Bir konteyner ne zaman durur? | PID 1 sonlandığında. |
| 5 | `exec "$@"` ne yapar? | Bash'in yerine CMD'deki programı koyar, o PID 1 olur ve sinyalleri alır. |
| 6 | ENTRYPOINT ve CMD birlikte ne çalıştırır? | CMD, ENTRYPOINT'e argüman olur: `init.sh nginx -g "daemon off;"`. |
| 7 | `daemon off;` neden? | NGINX arka plana geçerse PID 1 biter, konteyner kapanır. |
| 8 | `tail -f` neden yasak? | Sunucu çökse de konteyner ayakta görünür, sinyal sunucuya gitmez. |
| 9 | WordPress MariaDB'nin IP'sini nereden biliyor? | Bilmiyor. `mariadb` adını Docker'ın iç DNS'i IP'ye çeviriyor. |
| 10 | `EXPOSE 3306` silinirse? | Hiçbir şey olmaz, sadece bilgi satırı. |
| 11 | 3306'ya dışarıdan neden ulaşılamaz? | Compose'da mariadb için `ports:` yok. |
| 12 | `bind-address = 0.0.0.0` olmasa? | MariaDB sadece kendi konteynerinden bağlantı kabul eder, WordPress bağlanamaz. |
| 13 | Named volume ile bind mount farkı? Bizimki hangisi? | Named volume'u Docker yönetir, bind mount düz klasör yolu. Bizimki named volume, verisi `/home/<login>/data` içinde. |
| 14 | `make clean` sonrası veri durur mu? | Durur. `make fclean` siler. |
| 15 | Şifreler neden `.env`'de değil? | Ortam değişkenleri `docker inspect` ile görünür ve bütün süreçlere geçer. Secret sadece isteyen konteynere dosya olarak verilir. |
| 16 | `depends_on` tek başına neden yetmez? | Başlamayı bekler, hazır olmayı değil. `service_healthy` hazır olmayı bekler. |
| 17 | NGINX neden WordPress volume'una bağlı? | Resim, CSS, JS dosyalarını kendisi sunabilsin diye. |
| 18 | NGINX PHP çalıştırabilir mi? | Hayır. FastCGI ile php-fpm'e yollar. |
| 19 | `try_files ... /index.php?$args` ne yapar? | Dosyayı, sonra klasörü arar, yoksa isteği WordPress'in `index.php`'sine verir. |
| 20 | Tarayıcı neden sertifika uyarısı veriyor? | Sertifikayı tanınan bir otorite değil biz imzaladık. Trafik yine şifreli. |
| 21 | `'wpuser'@'%'` içindeki `%`? | Her adresten bağlanabilir. |
| 22 | `set -e` ne yapar? | Bir komut hata verince script'i durdurur. |
| 23 | `$$MYSQL_USER` içindeki çift `$`? | Compose değişkeni kendisi açmasın, konteynerin içinde açılsın diye. |
| 24 | Neden `debian:bookworm`, neden `latest` değil? | Güncel kararlı Debian 13, sondan bir önceki 12 bookworm. `latest` zamanla değişir ve subject yasaklıyor. |
| 25 | Neden Alpine değil Debian? | İkisi de serbest. Debian'da paketler ve ayar dosyaları daha tanıdık. |
| 26 | Konteyner içinde root mu çalışıyor? | `init.sh` kurulum için root başlar. İsteği işleyen süreçler root değil: `mariadbd` → mysql, php-fpm ve nginx işçileri → www-data. |
| 27 | `restart: always` ile `on-failure` farkı? | `on-failure` sadece hata koduyla çıkınca başlatır. `always` her çıkışta ve Docker yeniden başlayınca da başlatır. |
| 28 | Neden kendi ağımız var, varsayılan bridge değil? | Varsayılan bridge'de isimle bulma çalışmaz. |
| 29 | `resolver 127.0.0.11` ne işe yarıyor? | NGINX `wordpress` adını her istekte Docker DNS'ine sorar; WordPress yeni IP alsa da 502 olmaz. |
| 30 | Bonuslar neden `make bonus` ile ayrı? | Zorunlu kısım bonuslardan etkilenmesin diye. Bonus ancak zorunlu kısım kusursuzsa değerlendiriliyor. |

---

## 17. Hata görürsen

| Belirti | Muhtemel sebep | İlk bakılacak yer |
|---|---|---|
| `Connection refused` | NGINX çalışmıyor ya da `ports` yanlış | `make ps`, `docker logs nginx` |
| `403` | Volume'da `index.php` yok | `docker logs wordpress` |
| `502` | NGINX php-fpm'e ulaşamıyor | port eşleşmesi, `docker logs wordpress` |
| `500` / "Error establishing a database connection" | WordPress MariaDB'ye bağlanamıyor | `DB_HOST`, şifre |
| Sürekli `Restarting` | `init.sh` hata verip çıkıyor | `docker logs <servis>` |
| `missing secrets/...` | `make setup` çalıştırılmadı | `make setup LOGIN=<login>` |
