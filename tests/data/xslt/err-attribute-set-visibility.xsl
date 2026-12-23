<?xml version="1.0" encoding="UTF-8"?>
<!-- the visibility attribute is on one declaration of the attribute set
     only (XSLT 3.0 10.2.2) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:attribute-set name="a"><xsl:attribute name="x">1</xsl:attribute></xsl:attribute-set>
  <xsl:attribute-set name="a" visibility="public"><xsl:attribute name="y">2</xsl:attribute></xsl:attribute-set>
  <xsl:template match="/"><out xsl:use-attribute-sets="a"/></xsl:template>
</xsl:stylesheet>
