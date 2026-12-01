# Implantação em produção

Passo a passo para colocar o AutoPEI em **http://autopei.projetos.cn.ifrn.edu.br**, numa VM do campus, com Docker. O `docker-compose.yml` da raiz sobe três contêineres:

| Contêiner | O que é | Porta |
|---|---|---|
| `proxy` | Nginx, proxy reverso (`deploy/nginx/autopei.conf`) | 80 (pública) |
| `app` | AutoPEI (Streamlit) | 8501, só de dentro da VM |
| `db` | PostgreSQL 16 (dados e anexos) | nenhuma |

## 1. Pedir ao setor de TI

- VM com **Ubuntu Server 24.04**, **2 vCPUs, 4 GB de RAM e 40 GB de disco**.
- Registro DNS **autopei.projetos.cn.ifrn.edu.br** apontando para o IP da VM.
- Porta **80** liberada para a rede do IFRN (e **443**, quando houver HTTPS).
- Saída da VM para **suap.ifrn.edu.br** (porta 443), usada no login.

## 2. Instalar o Docker na VM

```bash
sudo apt update && sudo apt install -y docker.io docker-compose-v2 git
sudo usermod -aG docker $USER   # saia e entre de novo na sessão
```

## 3. Baixar o AutoPEI e configurar

```bash
sudo mkdir -p /opt/autopei && sudo chown $USER /opt/autopei
git clone https://github.com/fcobraulio/autopei.git /opt/autopei
cd /opt/autopei
cp deploy/env.producao.example .env
nano .env
```

No `.env`, preencha:

- `POSTGRES_PASSWORD` e `AUTOPEI_ADMIN_PASSWORD`: senhas fortes (`openssl rand -hex 16`).
- `AUTOPEI_SECRET_KEY`: `openssl rand -hex 32`.
- `SUAP_CLIENT_ID` e `SUAP_CLIENT_SECRET`: da aplicação cadastrada no SUAP (passo 4).
- Confira `SUAP_REDIRECT_URI=http://autopei.projetos.cn.ifrn.edu.br/` e `AUTOPEI_DEV=0`.

## 4. Cadastrar a aplicação no SUAP

Em **suap.ifrn.edu.br/api** → Aplicações OAuth → Adicionar:

- **Authorization grant type:** Authorization code
- **Redirect uris:** `http://autopei.projetos.cn.ifrn.edu.br/` (igual ao `.env`, com a barra final)
- **Client type:** Confidential
- **Algorithm:** No OIDC support

Copie o Client ID e o Client secret para o `.env`.

## 5. Subir

```bash
docker compose up -d --build
docker compose ps            # os três contêineres "running"; app "healthy" após ~30 s
docker compose logs -f app   # Ctrl+C para sair
```

Abra http://autopei.projetos.cn.ifrn.edu.br. Entre com o administrador do `.env` (**Deseja entrar com login e senha?**) e cadastre os gestores em **Administração → Campi e gestores**.

## 6. Cópia de segurança

Os laudos e anexos ficam **dentro do banco**, então o backup do banco é tudo o que precisa ser salvo.

```bash
./deploy/backup.sh                    # gera deploy/backups/autopei_AAAA-MM-DD_HHMM.sql.gz
crontab -e                            # e acrescente a linha abaixo (todo dia às 2h)
0 2 * * * cd /opt/autopei && ./deploy/backup.sh >> deploy/backups/backup.log 2>&1
```

O script mantém os 30 últimos arquivos. Copie a pasta `deploy/backups` para fora da VM com regularidade.

Para restaurar:

```bash
gunzip -c deploy/backups/autopei_2026-12-01_0200.sql.gz | docker compose exec -T db psql -U autopei autopei
```

## 7. Atualizar para uma nova versão

```bash
cd /opt/autopei
./deploy/backup.sh
git pull
docker compose up -d --build
```

## Se o campus já tiver um Nginx central

Se o `projetos.cn.ifrn.edu.br` já passa por um proxy reverso em outra máquina:

1. Na VM do AutoPEI, coloque `AUTOPEI_BIND=0.0.0.0` no `.env` e suba só o app e o banco: `docker compose up -d --build app db`.
2. No Nginx central, use `deploy/nginx/autopei.conf` trocando `server app:8501;` pelo IP da VM (ex.: `server 10.0.0.25:8501;`).
3. Libere a porta 8501 da VM **apenas** para o IP do Nginx central (ex.: `sudo ufw allow from 10.0.0.10 to any port 8501`).

O bloco `map $http_upgrade` e os cabeçalhos `Upgrade`/`Connection` são obrigatórios: o Streamlit usa WebSocket e, sem eles, a página fica carregando para sempre.

## HTTPS

O endereço pedido é `http://`. Como o AutoPEI guarda dados de saúde de estudantes, vale ativar HTTPS assim que o campus fornecer um certificado:

1. Copie o certificado para a VM (ex.: `deploy/nginx/certs/fullchain.pem` e `privkey.pem`) e monte a pasta no contêiner `proxy` (`./deploy/nginx/certs:/etc/nginx/certs:ro`), publicando também a porta 443.
2. Ative os blocos comentados no fim de `deploy/nginx/autopei.conf`.
3. Troque `SUAP_REDIRECT_URI` para `https://autopei.projetos.cn.ifrn.edu.br/` no `.env` **e** no cadastro da aplicação no SUAP.
4. `docker compose up -d`.

## Problemas comuns

| Sintoma | Causa provável |
|---|---|
| Página fica carregando para sempre | Proxy sem os cabeçalhos de WebSocket (veja a seção do Nginx central) |
| SUAP mostra erro de `redirect_uri` | `SUAP_REDIRECT_URI` diferente do cadastrado no SUAP (barra final, http/https) |
| "O login pelo SUAP ainda não foi configurado" | `SUAP_CLIENT_ID`/`SUAP_CLIENT_SECRET` vazios no `.env` |
| Erro ao anexar arquivo grande | Limite de 10 MB (`AUTOPEI_ANEXO_MAX_MB`) e `client_max_body_size` do Nginx |
| Tela com faixa laranja "MODO DE DESENVOLVIMENTO" | `AUTOPEI_DEV=1` no `.env`; em produção deve ser `0` |
