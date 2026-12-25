-- Qatar Property Market Analysis, 2020-2025
-- Creates the star schema: two dimension tables and one fact table.
-- Run this in an empty database. If the tables already exist, skip this file.

CREATE TABLE dbo.dim_area (
    area_key              BIGINT        NOT NULL,
    municipality_name_ar  NVARCHAR(200) NULL,
    municipality_name_en  NVARCHAR(200) NULL,
    district_name_ar      NVARCHAR(200) NULL,
    district_name_en      NVARCHAR(200) NULL,
    CONSTRAINT PK_dim_area PRIMARY KEY (area_key)
);

CREATE TABLE dbo.dim_property (
    property_key   BIGINT        NOT NULL,
    property_type  NVARCHAR(200) NULL,
    usage          NVARCHAR(200) NULL,
    CONSTRAINT PK_dim_property PRIMARY KEY (property_key)
);

-- One row = one property in a transaction. A transaction can cover several properties.
CREATE TABLE dbo.fact_property_sales (
    sale_key                      BIGINT         NOT NULL,
    registration_date             DATE           NULL,  -- 1,046 rows have no date in the source
    encrypted_transaction_number  NVARCHAR(50)   NULL,
    encrypted_parcel_number       NVARCHAR(50)   NULL,
    area_id                       BIGINT         NULL,
    property_id                   BIGINT         NULL,
    property_group                NVARCHAR(50)   NULL,  -- filled by 02_add_property_group.sql
    area_square_meters            FLOAT          NULL,
    share_area                    FLOAT          NULL,
    price_per_square_foot         DECIMAL(19, 4) NULL,
    price_per_square_meter        DECIMAL(19, 4) NULL,
    original_number_of_shares     NVARCHAR(50)   NULL,
    number_of_shares_2400         BIGINT         NULL,  -- 2,400 shares = the whole property
    share_value                   DECIMAL(19, 4) NULL,  -- value of the part that was sold
    property_value                DECIMAL(19, 4) NULL,  -- value of the whole property
    CONSTRAINT PK_fact_property_sales PRIMARY KEY (sale_key),
    CONSTRAINT FK_sales_area     FOREIGN KEY (area_id)     REFERENCES dbo.dim_area (area_key),
    CONSTRAINT FK_sales_property FOREIGN KEY (property_id) REFERENCES dbo.dim_property (property_key)
);
