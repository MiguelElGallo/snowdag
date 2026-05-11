{% macro snowdbt_tpch_source(table_name) %}
    {% if var('use_mutable_tpch_source', false) %}
        {{ return(source('tpch_mutable', table_name)) }}
    {% endif %}

    {{ return(source('tpch', table_name)) }}
{% endmacro %}

{% macro snowdbt_tpch_order_date_floor() %}
    {% set direct_floor = var('tpch_order_date_floor', '') %}
    {% if direct_floor %}
        {{ return("'" ~ direct_floor ~ "'::date") }}
    {% endif %}

    {% set floors = var('tpch_order_date_floor_by_target', {}) %}
    {% set target_floor = floors.get(target.name, floors.get('dev', '1992-01-01')) %}

    {{ return("'" ~ target_floor ~ "'::date") }}
{% endmacro %}
