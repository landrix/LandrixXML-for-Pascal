<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:result-document: suppress-indentation as an attribute value template, added to the output definition's -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output name="o" method="xml" indent="yes" suppress-indentation="a"/>
  <xsl:template match="/">
    <xsl:result-document format="o" suppress-indentation="{'b'} c">
      <r>
        <a><x><y/></x></a>
        <b><x><y/></x></b>
        <c><x><y/></x></c>
        <d><x><y/></x></d>
      </r>
    </xsl:result-document>
  </xsl:template>
</xsl:stylesheet>
