<?php

/**
 * @file
 * Creates the JavaScript translation file with the texts of every library
 * (drush php:script, run by setup.sh after the caches are rebuilt).
 *
 * Drupal finds JavaScript texts as pages use new libraries and, each time,
 * replaces the file; a script that another request is building meanwhile then
 * lacks the translations and logs a warning. With every library of the enabled
 * extensions read here, the file doesn't change afterwards.
 */

use Drupal\Core\Asset\AttachedAssets;

if (!\Drupal::moduleHandler()->moduleExists('locale')) {
  return;
}

$discovery = \Drupal::service('library.discovery');
$extensions = array_merge(
  ['core'],
  array_keys(\Drupal::moduleHandler()->getModuleList()),
  array_keys(\Drupal::service('theme_handler')->listInfo()),
);
$libraries = [];
foreach ($extensions as $extension) {
  foreach ($discovery->getLibrariesByExtension($extension) as $name => $library) {
    // Themes have libraries for modules that may not be installed.
    $providers = array_map(
      static fn (string $dependency): string => strtok($dependency, '/'),
      $library['dependencies'] ?? [],
    );
    if (!empty($library['js']) && !array_diff($providers, $extensions)) {
      $libraries[] = "{$extension}/{$name}";
    }
  }
}

// Collecting a page's scripts makes the Locale module read them.
$assets = AttachedAssets::createFromRenderArray(['#attached' => ['library' => $libraries]]);
\Drupal::service('asset.resolver')->getJsAssets($assets, FALSE, \Drupal::languageManager()->getCurrentLanguage());
echo 'JavaScript translations: ', count($libraries), " libraries read\n";
