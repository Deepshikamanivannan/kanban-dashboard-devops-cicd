
# Stage 1: Build React application
FROM node:24-alpine AS build

WORKDIR /app

COPY package.json package-lock.json ./

RUN npm ci

COPY . .

RUN npm run build

# Stage 2: Secure Nginx runtime
FROM nginxinc/nginx-unprivileged:alpine AS runtime

# Copy React build files with correct ownership
COPY --from=build --chown=101:101 /app/dist /usr/share/nginx/html

# Run as non-root user
USER 101:101

# Nginx unprivileged port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/ || exit 1

CMD ["nginx", "-g", "daemon off;"]
