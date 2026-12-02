FROM nginx:1.27-alpine AS brotli-build

RUN apk add --no-cache --virtual .build-deps \
      gcc musl-dev make pcre2-dev zlib-dev openssl-dev linux-headers git wget cmake \
 && wget -q https://nginx.org/download/nginx-1.27.5.tar.gz -O /tmp/nginx.tar.gz \
 && mkdir -p /src \
 && tar -xzf /tmp/nginx.tar.gz -C /src \
 && git clone --depth 1 --recurse-submodules --shallow-submodules https://github.com/google/ngx_brotli.git /src/ngx_brotli \
 && mkdir -p /src/ngx_brotli/deps/brotli/out \
 && cd /src/ngx_brotli/deps/brotli/out \
 && cmake .. -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
 && make \
 && cd /src/nginx-1.27.5 \
 && ./configure --with-compat --add-dynamic-module=/src/ngx_brotli \
 && make modules

FROM alpine:3.20 AS web-assets

RUN apk add --no-cache brotli
COPY build/web /web
RUN set -e; \
    version=$(sha256sum /web/main.dart.js /web/flutter_bootstrap.js | sha256sum | cut -c1-16); \
    sed -i "s/__WEB_BUILD_ID__/$version/g" /web/index.html /web/flutter_bootstrap.js; \
    echo "$version" > /web/build-version.txt; \
    for file in main.dart.js flutter_bootstrap.js canvaskit/chromium/canvaskit.wasm canvaskit/chromium/canvaskit.js assets/fonts/NotoSansSC-UI.otf assets/fonts/NotoSansSC-Regular.otf; do \
      if [ -f "/web/$file" ]; then brotli -q 11 -f "/web/$file"; fi; \
    done

FROM nginx:1.27-alpine

COPY --from=brotli-build /src/nginx-1.27.5/objs/ngx_http_brotli_filter_module.so /usr/lib/nginx/modules/
COPY --from=brotli-build /src/nginx-1.27.5/objs/ngx_http_brotli_static_module.so /usr/lib/nginx/modules/
RUN sed -i '1i load_module /usr/lib/nginx/modules/ngx_http_brotli_filter_module.so;' /etc/nginx/nginx.conf \
 && sed -i '1i load_module /usr/lib/nginx/modules/ngx_http_brotli_static_module.so;' /etc/nginx/nginx.conf

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=web-assets /web /usr/share/nginx/html

EXPOSE 80
