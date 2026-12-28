<?xml version="1.0" encoding="UTF-8"?>
<!-- an attribute at the top of a result document: the content is
     normalized as serialization does it, SENR0001 (XSLT 3.0 25.1 and
     2.3.6.1) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:result-document href="out.xml"><xsl:attribute name="a">1</xsl:attribute></xsl:result-document>
  </xsl:template>
</xsl:stylesheet>
