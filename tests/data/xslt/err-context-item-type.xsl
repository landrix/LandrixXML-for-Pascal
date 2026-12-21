<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item as="xs:string" and an untyped attribute as the
     context item: no atomization, XTTE0590 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
  <xsl:template name="t">
    <xsl:context-item as="xs:string"/>
    <t><xsl:value-of select="."/></t>
  </xsl:template>
  <xsl:template match="/">
    <xsl:variable name="e"><e a="x"/></xsl:variable>
    <out>
      <xsl:for-each select="$e/e/@a">
        <xsl:call-template name="t"/>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>
