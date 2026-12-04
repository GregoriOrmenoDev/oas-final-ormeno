# Etapa 1: validar el JavaScript y preparar los estaticos.
FROM node:22-alpine AS build
WORKDIR /app
COPY app.js index.html styles.css ./
RUN node --check app.js

# Etapa 2: servidor web sin privilegios (usuario nginx, UID 101).
FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/index.html /app/app.js /app/styles.css /usr/share/nginx/html/
EXPOSE 8080
