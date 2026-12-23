<?xml version="1.0" encoding="UTF-8"?>
<!-- version 2.0 and later: a static error -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:x="urn:x" xmlns:exsl="http://exslt.org/common" exclude-result-prefixes="#all">
  <xsl:template match="/">
    <out><xsl:if test="false()"><xsl:value-of select="x:f(1)"/></xsl:if></out>
  </xsl:template>
</xsl:stylesheet>
