FROM ezintz/dockerize:0.19.1 AS dockerize

FROM nginx:1.31-alpine
COPY --from=dockerize /usr/local/bin/dockerize /usr/local/bin/
COPY default.conf.tmpl /etc/dockerize/
ENTRYPOINT ["dockerize", \
  "-template-strict", \
  "-template", "/etc/dockerize/default.conf.tmpl:/etc/nginx/conf.d/default.conf", \
  "-exec"]
CMD ["nginx", "-g", "daemon off;"]
