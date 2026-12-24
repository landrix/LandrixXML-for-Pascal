<?xml version="1.0" encoding="UTF-8"?>
<!-- white space around the computed name of xsl:attribute is removed
     (XSLT 2.0 erratum E2) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:attribute name="{' a '}">1</xsl:attribute></out>
  </xsl:template>
</xsl:stylesheet>
