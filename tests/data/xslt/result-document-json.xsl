<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:result-document method="json" for the principal result, allow-duplicate-names as an attribute value template. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:param name="dupes" select="true()"/>
  <xsl:template match="/">
    <xsl:result-document method="json" indent="no" allow-duplicate-names="{$dupes}" build-tree="false">
      <xsl:map>
        <xsl:map-entry key="1" select="1"/>
        <xsl:map-entry key="'1'" select="2"/>
      </xsl:map>
    </xsl:result-document>
  </xsl:template>
</xsl:stylesheet>
