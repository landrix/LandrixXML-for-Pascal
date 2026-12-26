<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <!-- document-node() in parentheses is on the self axis, as it is alone -->
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:mode name="a"/>
  <xsl:mode name="b"/>
  <xsl:mode name="c"/>
  <xsl:mode name="d"/>
  <xsl:template match="(document-node() | Batch)/Invoice" mode="a"><a id="{@id}"/></xsl:template>
  <xsl:template match="(document-node())/Invoice" mode="b"><b id="{@id}"/></xsl:template>
  <xsl:template match="(document-node(element(Invoice)) | Batch)//Line" mode="c"><c id="{@id}"/></xsl:template>
  <xsl:template match="(document-node(element(Order)) | Batch)//Line" mode="d"><d id="{@id}"/></xsl:template>
  <xsl:mode name="e"/>
  <xsl:template match="(child::document-node() | Batch)/Invoice" mode="e"><e id="{@id}"/></xsl:template>
  <xsl:template match="/">
    <o>
      <xsl:apply-templates select="Invoice" mode="a"/>
      <xsl:apply-templates select="Invoice" mode="b"/>
      <xsl:apply-templates select="Invoice/Line" mode="c"/>
      <xsl:apply-templates select="Invoice/Line" mode="d"/>
      <xsl:apply-templates select="Invoice" mode="e"/>
    </o>
  </xsl:template>
</xsl:stylesheet>
