<?xml version="1.0" encoding="UTF-8"?>
<!-- the adaptive output method (XSLT 3.0): maps, nodes, an attribute, atomic values, a function item. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="adaptive"/>
  <xsl:template match="/">
    <xsl:map-entry key="'a'" select="1"/>
    <xsl:sequence select="name#1"/>
    <xsl:sequence select="1 to 3, 'str', 2.5e0, true()"/>
    <xsl:attribute name="att" select="'v'"/>
    <e><f/></e>
    <xsl:comment>c</xsl:comment>
    <xsl:sequence select="[1, (2, 3)]"/>
  </xsl:template>
</xsl:stylesheet>
