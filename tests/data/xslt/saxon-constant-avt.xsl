<?xml version="1.0" encoding="UTF-8"?>
<!-- an invalid serialization attribute of xsl:result-document computed
     by an expression with a constant value is a dynamic error -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:result-document cdata-section-elements="{'1bad'}"><out/></xsl:result-document>
  </xsl:template>
</xsl:stylesheet>
