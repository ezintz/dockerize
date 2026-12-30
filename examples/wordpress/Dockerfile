FROM ezintz/dockerize:0.19.1 AS dockerize

FROM wordpress:7.1-php8.4-apache
COPY --from=dockerize /usr/local/bin/dockerize /usr/local/bin/
COPY php.ini.tmpl /etc/dockerize/
# Not in wp-content, where everybody could download the log file.
RUN install -d -o www-data -g www-data /var/log/wordpress
# sh puts the password into the address. "exec" makes dockerize the main process, so that it gets the
# stop signal. Everybody who can list the processes of the container or its host sees the password.
ENTRYPOINT ["sh", "-c", "exec dockerize \
  -wait \"mysql://$WORDPRESS_DB_USER:$WORDPRESS_DB_PASSWORD@$WORDPRESS_DB_HOST/$WORDPRESS_DB_NAME\" \
  -timeout 60s \
  -template /etc/dockerize/php.ini.tmpl:/usr/local/etc/php/conf.d/site.ini \
  -stderr /var/log/wordpress/debug.log \
  docker-entrypoint.sh \"$@\"", "sh"]
# The image asks for SIGWINCH, with which Apache finishes open requests, but dockerize does not pass
# that on. With SIGTERM, Apache stops at once and open requests, such as uploads, are cut off.
STOPSIGNAL SIGTERM
CMD ["apache2-foreground"]
