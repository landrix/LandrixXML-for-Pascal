<?xml version="1.0" encoding="UTF-8"?>
<!-- the json output method: two keys with the same string (1 and '1') are SERE0022 without allow-duplicate-names. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:output method="json"/>
  <xsl:template match="/">
    <xsl:map>
      <xsl:map-entry key="1" select="1"/>
      <xsl:map-entry key="'1'" select="2"/>
    </xsl:map>
  </xsl:template>
</xsl:stylesheet>
