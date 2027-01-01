# Drupal Commerce on the Docker Official Drupal image: the image's Composer
# project (/opt/drupal, drupal/recommended-project) plus Commerce and Drush,
# and the bcmath extension Commerce needs. The code lives in the image;
# settings come from the stack (config/drupal/settings.php, environment).
ARG DRUPAL_VERSION=11.5.1
ARG PHP_VERSION=8.5
FROM drupal:${DRUPAL_VERSION}-php${PHP_VERSION}-fpm-alpine

ARG DRUPAL_VERSION
ARG COMMERCE_VERSION=3.4.2
ARG DRUSH_VERSION=13.8.1
# masterminds/html5 with its security fixes: drupal/core accepts it (^2.12.0),
# but drupal/core-recommended pins 2.12.0, which Composer refuses (security
# advisories). The alias ("<installed> as <pinned>") satisfies that pin.
# Empty = the version Drupal pins.
ARG HTML5_VERSION="2.15.1 as 2.12.0"
# The shop's theme, as a contributed project: it takes the place of the copy
# in Drupal 11's core, which is deprecated. Empty = core's copy.
ARG OLIVERO_VERSION=2.0.0
# More Composer packages (contrib modules, themes), space separated, e.g.
# "drupal/commerce_shipping:^3 drupal/admin_toolbar".
ARG DRUPAL_EXTRA_PACKAGES=""

# bcmath: required by Commerce; APCu: recommended by Drupal (status report).
RUN set -eux; \
    apk add --no-cache su-exec; \
    apk add --no-cache --virtual .build-deps $PHPIZE_DEPS; \
    docker-php-ext-install -j"$(nproc)" bcmath; \
    pecl install apcu; \
    docker-php-ext-enable apcu; \
    apk del --no-network .build-deps; \
    rm -rf /tmp/pear; \
    php -m | grep -q '^bcmath$'; \
    php -m | grep -q '^apcu$'

WORKDIR /opt/drupal
ENV COMPOSER_ALLOW_SUPERUSER=1
RUN set -eux; \
    composer require --no-interaction --update-with-all-dependencies \
        "drupal/core-recommended:${DRUPAL_VERSION}" \
        "drupal/core-composer-scaffold:${DRUPAL_VERSION}" \
        "drupal/commerce:${COMMERCE_VERSION}" \
        "drush/drush:${DRUSH_VERSION}" \
        ${HTML5_VERSION:+"masterminds/html5:${HTML5_VERSION}"} \
        ${OLIVERO_VERSION:+"drupal/olivero:${OLIVERO_VERSION}"} \
        ${DRUPAL_EXTRA_PACKAGES}; \
    composer show drupal/commerce | grep -q "^versions : \* ${COMMERCE_VERSION}$"; \
    composer clear-cache; \
    # Commerce's admin card uses Drupal's scripts without declaring them: it
    # loads first and fails on the order page, which loses the translations of
    # its scripts. Nothing to do once Commerce declares them.
    card=web/modules/contrib/commerce/components/commerce-admin-card/commerce-admin-card.component.yml; \
    if [ -f "${card}" ] && ! grep -q '^libraryOverrides:' "${card}"; then \
        printf '\nlibraryOverrides:\n  dependencies:\n    - core/drupal\n    - core/once\n' >> "${card}"; \
    fi; \
    # Writable mount points owned by www-data (82): new volumes inherit it.
    mkdir -p web/sites/default/files /var/www/private /var/www/config/sync; \
    chown www-data:www-data web/sites/default/files /var/www/private /var/www/config/sync; \
    # The web root for Caddy (copied to the `web` volume by setup), with a
    # build id.
    echo "${DRUPAL_VERSION} ${COMMERCE_VERSION} $(date -u +%Y%m%dT%H%M%SZ)" > web/.build

ENV PATH=/opt/drupal/vendor/bin:${PATH} \
    DRUPAL_VERSION=${DRUPAL_VERSION} \
    COMMERCE_VERSION=${COMMERCE_VERSION}
