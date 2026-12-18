FROM dhi.io/openresty:1.31.9.1-debian13-dev AS builder

RUN luarocks --tree=/usr/share/openresty/luajit \
             --lua-dir=/usr/share/openresty/luajit \
             LUA_INCDIR=/usr/share/openresty/luajit/include/luajit-2.1 \
             install lua-resty-openidc

FROM dhi.io/openresty:1.31.9.1-debian13

COPY --from=builder /usr/share/openresty/luajit/lib/lua/5.1 /usr/share/openresty/luajit/lib/lua/5.1
COPY --from=builder /usr/share/openresty/luajit/share/lua/5.1 /usr/share/openresty/luajit/share/lua/5.1

COPY --chmod=0644 ./src/nginx.conf /opt/openresty/nginx/conf/nginx.conf
COPY --chmod=0644 ./src/oidc.conf /etc/nginx/conf.d/oidc.conf
COPY --chmod=0644 ./src/healthz.conf /etc/nginx/conf.d/healthz.conf
COPY --chmod=0644 ./src/client.conf /etc/nginx/oidc/client.conf
COPY --chmod=0644 ./src/logout.conf /etc/nginx/oidc/logout.conf
COPY --chmod=0644 ./src/index.html /usr/share/nginx/html/index.html

EXPOSE 8080 8000
USER 65532
ENTRYPOINT ["/opt/openresty/bin/openresty"]
CMD ["-c", "/opt/openresty/nginx/conf/nginx.conf", "-g", "daemon off;"]
