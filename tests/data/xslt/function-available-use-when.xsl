<?xml version="1.0" encoding="UTF-8"?>
<!-- function-available() in use-when: false for current,
     current-group, current-grouping-key, key, regex-group, document,
     current-output-uri, stream-available, unparsed-entity-uri and
     unparsed-entity-public-id -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <f n="current#0"><xsl:attribute name="v" use-when="function-available('current', 0)">true</xsl:attribute></f>
      <f n="format-dateTime#2"><xsl:attribute name="v" use-when="function-available('format-dateTime', 2)">true</xsl:attribute></f>
      <f n="format-dateTime#5"><xsl:attribute name="v" use-when="function-available('format-dateTime', 5)">true</xsl:attribute></f>
      <f n="format-date#2"><xsl:attribute name="v" use-when="function-available('format-date', 2)">true</xsl:attribute></f>
      <f n="format-date#5"><xsl:attribute name="v" use-when="function-available('format-date', 5)">true</xsl:attribute></f>
      <f n="format-time#2"><xsl:attribute name="v" use-when="function-available('format-time', 2)">true</xsl:attribute></f>
      <f n="format-time#5"><xsl:attribute name="v" use-when="function-available('format-time', 5)">true</xsl:attribute></f>
      <f n="current-group#0"><xsl:attribute name="v" use-when="function-available('current-group', 0)">true</xsl:attribute></f>
      <f n="current-grouping-key#0"><xsl:attribute name="v" use-when="function-available('current-grouping-key', 0)">true</xsl:attribute></f>
      <f n="generate-id#0"><xsl:attribute name="v" use-when="function-available('generate-id', 0)">true</xsl:attribute></f>
      <f n="generate-id#1"><xsl:attribute name="v" use-when="function-available('generate-id', 1)">true</xsl:attribute></f>
      <f n="key#2"><xsl:attribute name="v" use-when="function-available('key', 2)">true</xsl:attribute></f>
      <f n="key#3"><xsl:attribute name="v" use-when="function-available('key', 3)">true</xsl:attribute></f>
      <f n="format-number#2"><xsl:attribute name="v" use-when="function-available('format-number', 2)">true</xsl:attribute></f>
      <f n="format-number#3"><xsl:attribute name="v" use-when="function-available('format-number', 3)">true</xsl:attribute></f>
      <f n="system-property#1"><xsl:attribute name="v" use-when="function-available('system-property', 1)">true</xsl:attribute></f>
      <f n="function-available#1"><xsl:attribute name="v" use-when="function-available('function-available', 1)">true</xsl:attribute></f>
      <f n="function-available#2"><xsl:attribute name="v" use-when="function-available('function-available', 2)">true</xsl:attribute></f>
      <f n="element-available#1"><xsl:attribute name="v" use-when="function-available('element-available', 1)">true</xsl:attribute></f>
      <f n="regex-group#1"><xsl:attribute name="v" use-when="function-available('regex-group', 1)">true</xsl:attribute></f>
      <f n="doc#1"><xsl:attribute name="v" use-when="function-available('doc', 1)">true</xsl:attribute></f>
      <f n="doc-available#1"><xsl:attribute name="v" use-when="function-available('doc-available', 1)">true</xsl:attribute></f>
      <f n="document#1"><xsl:attribute name="v" use-when="function-available('document', 1)">true</xsl:attribute></f>
      <f n="document#2"><xsl:attribute name="v" use-when="function-available('document', 2)">true</xsl:attribute></f>
      <f n="static-base-uri#0"><xsl:attribute name="v" use-when="function-available('static-base-uri', 0)">true</xsl:attribute></f>
      <f n="resolve-uri#1"><xsl:attribute name="v" use-when="function-available('resolve-uri', 1)">true</xsl:attribute></f>
      <f n="unparsed-text#1"><xsl:attribute name="v" use-when="function-available('unparsed-text', 1)">true</xsl:attribute></f>
      <f n="unparsed-text#2"><xsl:attribute name="v" use-when="function-available('unparsed-text', 2)">true</xsl:attribute></f>
      <f n="unparsed-text-available#1"><xsl:attribute name="v" use-when="function-available('unparsed-text-available', 1)">true</xsl:attribute></f>
      <f n="unparsed-text-available#2"><xsl:attribute name="v" use-when="function-available('unparsed-text-available', 2)">true</xsl:attribute></f>
      <f n="unparsed-text-lines#1"><xsl:attribute name="v" use-when="function-available('unparsed-text-lines', 1)">true</xsl:attribute></f>
      <f n="unparsed-text-lines#2"><xsl:attribute name="v" use-when="function-available('unparsed-text-lines', 2)">true</xsl:attribute></f>
      <f n="json-doc#1"><xsl:attribute name="v" use-when="function-available('json-doc', 1)">true</xsl:attribute></f>
      <f n="json-doc#2"><xsl:attribute name="v" use-when="function-available('json-doc', 2)">true</xsl:attribute></f>
      <f n="type-available#1"><xsl:attribute name="v" use-when="function-available('type-available', 1)">true</xsl:attribute></f>
      <f n="current-output-uri#0"><xsl:attribute name="v" use-when="function-available('current-output-uri', 0)">true</xsl:attribute></f>
      <f n="stream-available#1"><xsl:attribute name="v" use-when="function-available('stream-available', 1)">true</xsl:attribute></f>
      <f n="unparsed-entity-uri#1"><xsl:attribute name="v" use-when="function-available('unparsed-entity-uri', 1)">true</xsl:attribute></f>
      <f n="unparsed-entity-public-id#1"><xsl:attribute name="v" use-when="function-available('unparsed-entity-public-id', 1)">true</xsl:attribute></f>
    </out>
  </xsl:template>
</xsl:stylesheet>
