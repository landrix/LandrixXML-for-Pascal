<?xml version="1.0" encoding="UTF-8"?>
<!-- The sibling-axis idioms of XSLT 1.0 stylesheets (a count or a sum over
     the preceding or following siblings of every element, with a predicate
     on an attribute), in backwards compatible mode (line 1) and without it
     (line 2, a type error as its code); expected output from Saxon HE 12.9.
     The values an attribute is compared with: a string, a number, a
     boolean, a date, a sequence, a variable, current()/@t, a value that
     depends on the focus, an attribute that is missing; the positions on a
     reverse axis after such a predicate; ancestors and preceding nodes in
     document order; an error raised by the value. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
    exclude-result-prefixes="xs err">
  <xsl:output method="text"/>
  <xsl:param name="zz" select="'zz'"/>
  <xsl:variable name="set" select="('a', 'c')"/>
  <xsl:template match="/">
    <xsl:apply-templates select="list/x"/>
    <xsl:apply-templates select="//z"/>
    <xsl:text>error </xsl:text>
    <xsl:try>
      <xsl:value-of select="count(list/x[3]/preceding-sibling::x[@t = xs:integer($zz)])"/>
      <xsl:catch><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch>
    </xsl:try>
    <xsl:text> </xsl:text>
    <xsl:try>
      <xsl:value-of select="count(list/x[3]/following-sibling::x[xs:integer($zz) = @t])"/>
      <xsl:catch><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch>
    </xsl:try>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template match="x">
    <xsl:call-template name="one"/>
    <xsl:call-template name="two"/>
  </xsl:template>
  <xsl:template name="one" version="1.0">
    <xsl:text>1 </xsl:text>
    <xsl:value-of select="count(preceding-sibling::x)"/>
    <xsl:text> sum=</xsl:text>
    <xsl:value-of select="sum(preceding-sibling::x/@a)"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="sum(preceding-sibling::x[@t = 'a']/@a)"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="sum(following-sibling::*/@a)"/>
    <xsl:text> t=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = 'a'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x['a' != @t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[@t = current()/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(../x[@t = current()/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[$set = @t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = ../x[1]/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = /list/x[2]/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t &lt; 'b'])"/>
    <xsl:text> n=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@n = 2])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@n != 2])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@n &lt; 3])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[2 >= @n])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@n = '2'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[@n = current()/@n])"/>
    <xsl:text> u=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@u = true()])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@u = false()])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@u != ''])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@missing = 'a'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = ()])"/>
    <xsl:text> d=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@d = xs:date('2024-01-01')])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@d > xs:date('2023-12-31')])"/>
    <xsl:text> pos=</xsl:text>
    <xsl:value-of select="preceding-sibling::x[1]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[last()]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'a'][1]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'a'][last()]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'b'][2]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="following-sibling::x[@t = current()/@t][2]/@a"/>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template name="two">
    <xsl:text>2 </xsl:text>
    <xsl:value-of select="count(preceding-sibling::x)"/>
    <xsl:text> sum=</xsl:text>
    <xsl:value-of select="sum(preceding-sibling::x/@a)"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="sum(preceding-sibling::x[@t = 'a']/@a)"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="sum(following-sibling::*/@a)"/>
    <xsl:text> t=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = 'a'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x['a' != @t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[@t = current()/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(../x[@t = current()/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[$set = @t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = ../x[1]/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = /list/x[2]/@t])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t &lt; 'b'])"/>
    <xsl:text> n=</xsl:text>
    <xsl:try>
      <xsl:value-of select="count(preceding-sibling::x[@n = 2])"/>
      <xsl:catch><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch>
    </xsl:try>
    <xsl:text>,</xsl:text>
    <xsl:try>
      <xsl:value-of select="count(preceding-sibling::x[2 >= @n])"/>
      <xsl:catch><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch>
    </xsl:try>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@n = '2'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(following-sibling::x[@n = current()/@n])"/>
    <xsl:text> u=</xsl:text>
    <xsl:try>
      <xsl:value-of select="count(preceding-sibling::x[@u = true()])"/>
      <xsl:catch><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch>
    </xsl:try>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@u != ''])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@missing = 'a'])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@t = ()])"/>
    <xsl:text> d=</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@d = xs:date('2024-01-01')])"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="count(preceding-sibling::x[@d > xs:date('2023-12-31')])"/>
    <xsl:text> pos=</xsl:text>
    <xsl:value-of select="preceding-sibling::x[1]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[last()]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'a'][1]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'a'][last()]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="preceding-sibling::x[@t = 'b'][2]/@a"/>
    <xsl:text>,</xsl:text>
    <xsl:value-of select="following-sibling::x[@t = current()/@t][2]/@a"/>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
  <xsl:template match="z">
    <xsl:text>z </xsl:text>
    <xsl:value-of select="ancestor::*/name()" separator="/"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="ancestor-or-self::*[@t = 'a']/name()" separator="/"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="ancestor::*[@t][1]/@t"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="count(preceding::x[@t = 'b'])"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="preceding::x[@t = current()/../../@t][2]/@a"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="sum(preceding::*/@a)"/>
    <xsl:text> </xsl:text>
    <xsl:value-of select="count(preceding-sibling::z/@t)"/>
    <xsl:text>&#10;</xsl:text>
  </xsl:template>
</xsl:stylesheet>
