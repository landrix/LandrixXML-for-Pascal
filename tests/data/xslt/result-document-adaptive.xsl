<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:result-document method="adaptive" with item-separator for the principal result. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:result-document method="adaptive" item-separator="|" omit-xml-declaration="yes">
      <xsl:map-entry key="'a'" select="22"/>
      <elem/>
      <xsl:attribute name="a" select="5"/>
    </xsl:result-document>
  </xsl:template>
</xsl:stylesheet>
