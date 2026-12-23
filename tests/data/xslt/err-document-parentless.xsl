<?xml version="1.0" encoding="UTF-8"?>
<!-- XTDE1162: document() with an attribute without a parent, which has no base URI -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="v" as="attribute()"><xsl:attribute name="a" select="'_data.xml'"/></xsl:variable>
  <xsl:template match="/">
    <out><xsl:copy-of select="document($v)"/></out>
  </xsl:template>
</xsl:stylesheet>
