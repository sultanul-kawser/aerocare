<?php
// AeroCare configuration. Keep this file outside the public web root.
// XAMPP defaults: MySQL user "root" with an empty password.
$allowDemoReset = getenv('AEROCARE_ALLOW_DEMO_RESET');

return [
    'app_name' => 'AeroCare',
    'timezone' => 'Asia/Dhaka',
    'allow_demo_reset' => !in_array(strtolower($allowDemoReset === false ? 'true' : $allowDemoReset), ['0', 'false', 'no'], true),
    'db' => [
        'host' => getenv('AEROCARE_DB_HOST') ?: '127.0.0.1',
        'port' => (int) (getenv('AEROCARE_DB_PORT') ?: 3306),
        'name' => getenv('AEROCARE_DB_NAME') ?: 'aerocare',
        'user' => getenv('AEROCARE_DB_USER') ?: 'root',
        'pass' => getenv('AEROCARE_DB_PASS') !== false ? getenv('AEROCARE_DB_PASS') : '',
    ],
    // Used by the scripted demonstration.
    'demo' => [
        'aircraft_id'    => 1,
        'component_id'   => 1,
        'technician_id'  => 2,   // Nusrat Jahan - licensed inspector + Engine skill
        'inspector_id'   => 7,   // Kamal Uddin  - independent inspector
        'part_id'        => 1,   // engine oil filter
        'reading_value'  => 9.80,
    ],
];
