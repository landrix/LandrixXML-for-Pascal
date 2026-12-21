<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors">
  <xsl:template match="/">
    <out><xsl:try select="1"><xsl:catch/></xsl:try><xsl:value-of select="$err:code"/></out>
  </xsl:template>
</xsl:stylesheet>
