FROM node:24.23.0-alpine3.25 AS build

WORKDIR /web

COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY . .
ARG VITE_GRADTRACK_API_BASE_URL=/api
ENV VITE_GRADTRACK_API_BASE_URL=${VITE_GRADTRACK_API_BASE_URL}
RUN npm run build

FROM nginx:1.30.8-alpine3.24

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /web/dist /usr/share/nginx/html
RUN sed -i -E 's#^pid[[:space:]]+[^;]*nginx\.pid;#pid /tmp/nginx.pid;#' /etc/nginx/nginx.conf \
    && grep -Eq '^pid /tmp/nginx\.pid;$' /etc/nginx/nginx.conf

USER nginx
EXPOSE 8080
CMD ["nginx", "-g", "daemon off;"]
