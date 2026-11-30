<?xml version="1.0" encoding="UTF-8"?>
<!-- The delimiter of an attribute value with a character map: apostrophes
     for a value that has a quotation mark and no apostrophe (once mapped)
     if it has a character from the lowest to the highest mapped one
     (code points), mapped or not, as Saxon writes it; quotation marks
     otherwise (a value below or above that range, with an apostrophe,
     a character beyond the BMP above the range). -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output use-character-maps="m" omit-xml-declaration="yes"/>
  <xsl:character-map name="m">
    <xsl:output-character character="&amp;" string="AND"/>
    <xsl:output-character character="t" string="[T]"/>
    <xsl:output-character character="&#xE000;" string="PUA"/>
  </xsl:character-map>
  <xsl:template match="/">
    <r>
      <a mapped='&amp;"' unmapped='"2"' below='"%"' none='"!"' apos="&quot;2'" plain="2"/>
      <b bmp='"&#x4E00;"' above='"&#x1F600;"' top='"&#xE000;"' after='"&#xE001;"'/>
      <c><xsl:attribute name="v" select="'&quot;t&quot;'"/>t</c>
    </r>
  </xsl:template>
</xsl:stylesheet>
