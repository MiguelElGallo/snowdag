{% macro snowdbt_validate_dev_schema_suffix(raw_suffix) -%}
    {%- set raw = raw_suffix ~ '' -%}
    {%- set suffix = raw | trim -%}
    {%- set allowed = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_' -%}

    {%- if raw != suffix -%}
        {%- do exceptions.raise_compiler_error("dev_schema_suffix cannot contain leading or trailing spaces.") -%}
    {%- endif -%}
    {%- if suffix != '' -%}
        {%- if target.name != 'dev' -%}
            {%- do exceptions.raise_compiler_error("dev_schema_suffix is only supported when target.name is dev.") -%}
        {%- endif -%}
        {%- if suffix != suffix | upper -%}
            {%- do exceptions.raise_compiler_error("dev_schema_suffix must use uppercase letters, numbers, and underscores only.") -%}
        {%- endif -%}
        {%- if suffix | length > 64 -%}
            {%- do exceptions.raise_compiler_error("dev_schema_suffix must be 64 characters or fewer.") -%}
        {%- endif -%}
        {%- for character in suffix -%}
            {%- if character not in allowed -%}
                {%- do exceptions.raise_compiler_error("dev_schema_suffix must use uppercase letters, numbers, and underscores only.") -%}
            {%- endif -%}
        {%- endfor -%}
    {%- endif -%}

    {{ suffix }}
{%- endmacro %}

{% macro snowdbt_schema_name(base_schema_name) -%}
    {%- set suffix = snowdbt_validate_dev_schema_suffix(var('dev_schema_suffix', '')) | trim -%}
    {%- set base = base_schema_name | trim -%}

    {%- if target.name == 'dev' and suffix != '' -%}
        {{ base }}_{{ suffix }}
    {%- else -%}
        {{ base }}
    {%- endif -%}
{%- endmacro %}

{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ snowdbt_schema_name(target.schema) }}
    {%- else -%}
        {{ snowdbt_schema_name(custom_schema_name) }}
    {%- endif -%}
{%- endmacro %}
