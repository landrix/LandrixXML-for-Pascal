<?xml version="1.0" encoding="UTF-8"?>
<!-- an instruction XSLT 3.0 does not know in version 3.0: XTSE0010, also
     with xsl:fallback -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:array><xsl:fallback>array</xsl:fallback></xsl:array></out>
  </xsl:template>
</xsl:stylesheet>
