# Setup

![AI Chat](public/ai-agent.png)

[LM Studio](https://lmstudio.ai/) - for Docker setup inside server settings turn on "Serve on Local Network"

## Credentials
```sh
cp .env.sample .env
rm config/credentials.yml.enc
bin/rails credentials:edit
echo "RAILS_MASTER_KEY=$(cat config/master.key)" >> .env
```

## Docker compose
```sh
docker compose build
docker compose up -d
docker compose exec web bin/rails db:migrate
docker compose exec web bin/rails fodmap:embed
```
