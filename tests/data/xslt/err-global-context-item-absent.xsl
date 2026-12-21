<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:global-context-item use="absent": a global variable that reads
     the context item is XPDY0002 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:global-context-item use="absent"/>
  <xsl:variable name="v" select="name(/*)"/>
  <xsl:template match="/">
    <out><xsl:value-of select="$v"/></out>
  </xsl:template>
</xsl:stylesheet>
