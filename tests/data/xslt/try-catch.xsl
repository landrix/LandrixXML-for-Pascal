<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:try and xsl:catch: select and sequence constructor, the output of
     a failed xsl:try dropped, the name tests of errors in order, nested
     xsl:try, an error raised again in xsl:catch, the err:* variables, a
     variable declared inside xsl:try, xsl:fallback after xsl:catch -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:my="urn:my" xmlns:f="urn:f" exclude-result-prefixes="#all">
  <xsl:param name="zero" select="0"/>

  <xsl:function name="f:parse" as="xs:integer?">
    <xsl:param name="s" as="xs:string"/>
    <xsl:try select="xs:integer($s)">
      <xsl:catch errors="err:FORG0001" select="()"/>
    </xsl:try>
  </xsl:function>

  <xsl:template match="/">
    <out>
      <a><xsl:try select="1 div $zero"><xsl:catch select="'caught ' || $err:code"/></xsl:try></a>
      <b>
        <xsl:try>
          <dropped/>
          <xsl:value-of select="1 div $zero"/>
          <xsl:catch errors="err:FOAR0001"><caught/></xsl:catch>
        </xsl:try>
      </b>
      <c>
        <xsl:try select="error(QName('urn:my', 'E1'), 'my description', (1, 'two'))">
          <xsl:catch errors="err:*" select="'wrong'"/>
          <xsl:catch errors="my:E1">
            <code><xsl:value-of select="namespace-uri-from-QName($err:code), local-name-from-QName($err:code)"/></code>
            <description><xsl:value-of select="$err:description"/></description>
            <value><xsl:value-of select="$err:value"/></value>
          </xsl:catch>
          <xsl:catch errors="*" select="'wrong too'"/>
        </xsl:try>
      </c>
      <d><xsl:try select="error(QName('', 'E2'))"><xsl:catch errors="*:E2" select="'any namespace'"/></xsl:try></d>
      <e><xsl:try select="error(QName('urn:my', 'E3'))"><xsl:catch errors="Q{urn:my}*" select="'EQName'"/></xsl:try></e>
      <f><xsl:try select="error(QName('', 'E2'))"><xsl:catch errors="my:E2 E2" select="'no namespace'"/></xsl:try></f>
      <g>
        <xsl:try>
          <xsl:try select="1 div $zero">
            <xsl:catch errors="err:FORG0001" select="'inner'"/>
          </xsl:try>
          <xsl:catch errors="err:FOAR0001" select="'outer'"/>
        </xsl:try>
      </g>
      <h>
        <xsl:try>
          <xsl:try select="1 div $zero">
            <xsl:catch select="error(QName('urn:my', 'again'), 'raised again: ' || $err:code)"/>
          </xsl:try>
          <xsl:catch errors="my:*" select="string($err:code), $err:description"/>
        </xsl:try>
      </h>
      <i>
        <xsl:try>
          <xsl:value-of select="1 div $zero"/>
          <xsl:catch>
            <module><xsl:value-of select="ends-with($err:module, 'try-catch.xsl')"/></module>
            <line><xsl:value-of select="$err:line-number"/></line>
            <column><xsl:value-of select="exists($err:column-number)"/></column>
            <description><xsl:value-of select="exists($err:description)"/></description>
            <value><xsl:value-of select="empty($err:value)"/></value>
          </xsl:catch>
        </xsl:try>
      </i>
      <j><xsl:try><ok/><xsl:catch select="'wrong'"/></xsl:try></j>
      <k>
        <xsl:try>
          <xsl:variable name="v" select="xs:integer('x')"/>
          <xsl:value-of select="$v"/>
          <xsl:catch select="'variable ' || $err:code"/>
        </xsl:try>
      </k>
      <l><xsl:value-of select="f:parse('12'), f:parse('x'), f:parse('7')" separator=","/></l>
      <m>
        <xsl:try select="1 div $zero">
          <xsl:catch errors="err:FOAR0001" select="'with fallback'"/>
          <xsl:fallback>not run</xsl:fallback>
        </xsl:try>
      </m>
      <n><xsl:try rollback-output="no"><xsl:value-of select="1 div $zero"/><xsl:catch select="'no rollback'"/></xsl:try></n>
    </out>
  </xsl:template>
</xsl:stylesheet>
