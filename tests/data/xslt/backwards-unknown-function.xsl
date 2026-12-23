<?xml version="1.0" encoding="UTF-8"?>
<!-- version 1.0: a call of an unknown function is no static error, only evaluating it is (XTDE1425) -->
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:x="urn:x" xmlns:exsl="http://exslt.org/common" exclude-result-prefixes="#all">
  <xsl:template match="/">
    <out>
      <xsl:if test="false()"><xsl:value-of select="x:f(1)"/></xsl:if>
      <xsl:choose>
        <xsl:when test="function-available('exsl:none')"><xsl:value-of select="exsl:none(/)"/></xsl:when>
        <xsl:otherwise>no</xsl:otherwise>
      </xsl:choose>
    </out>
  </xsl:template>
</xsl:stylesheet>
