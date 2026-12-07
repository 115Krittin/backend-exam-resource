-- MySQL fixture for the INT161 practical mock exam.
CREATE DATABASE IF NOT EXISTS int161_mock
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE int161_mock;

CREATE TABLE IF NOT EXISTS brands (
    id BIGINT NOT NULL PRIMARY KEY,
    code CHAR(3) NOT NULL,
    name VARCHAR(100) NOT NULL,
    UNIQUE KEY uq_brands_code (code)
) ENGINE = InnoDB;

CREATE TABLE IF NOT EXISTS products (
    id BIGINT NOT NULL PRIMARY KEY,
    name VARCHAR(150) NOT NULL,
    color VARCHAR(30) NOT NULL,
    brand_id BIGINT NOT NULL,
    KEY idx_products_brand_id (brand_id),
    CONSTRAINT fk_products_brand FOREIGN KEY (brand_id) REFERENCES brands (id)
        ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

INSERT INTO brands (id, code, name) VALUES
    (1, 'AUR', 'Aurora'),
    (2, 'NOV', 'Nova'),
    (3, 'ORB', 'Orbit')
ON DUPLICATE KEY UPDATE id = brands.id;

INSERT INTO products (id, name, color, brand_id) VALUES
    (1, 'Desk Lamp', 'black', 1),
    (2, 'Desk Mat', 'black', 1),
    (3, 'Desk Stand', 'white', 1),
    (4, 'Desk Dock', 'black', 2),
    (5, 'Travel Hub', 'black', 1),
    (6, 'Desk Cable', 'black', 1),
    (7, 'Desk Tray', 'black', 2),
    (8, 'Travel Case', 'white', 3),
    (9, 'Desk Fan', 'white', 3),
    (10, 'Desk Clock', 'black', 1)
ON DUPLICATE KEY UPDATE id = products.id;
