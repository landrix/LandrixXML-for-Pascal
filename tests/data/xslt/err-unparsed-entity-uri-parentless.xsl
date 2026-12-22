<?xml version="1.0" encoding="UTF-8"?>
<!-- unparsed-entity-uri() for a node whose root is no document node:
     XTDE1370 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="e" as="element()"><e/></xsl:variable>
    <out v="{$e/unparsed-entity-uri('x')}"/>
  </xsl:template>
</xsl:stylesheet>
